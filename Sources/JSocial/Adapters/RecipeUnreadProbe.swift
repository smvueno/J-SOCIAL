import Foundation
import WebKit

/// Evaluates bundled / overlay `unread.js` (`__jsocialProbeUnread`) with title/selector fallback.
@MainActor
final class RecipeUnreadProbe: UnreadProbe {
    private let catalog: RecipeCatalog
    private let scriptLoader: (String) -> String?

    init(
        catalog: RecipeCatalog = .shared,
        scriptLoader: @escaping (String) -> String? = { RecipeCatalog.shared.unreadScriptSource(forRecipeID: $0) }
    ) {
        self.catalog = catalog
        self.scriptLoader = scriptLoader
    }

    func probeUnread(account: Account, webView: WKWebView) async -> UnreadSnapshot? {
        let recipe = catalog.recipe(id: account.recipeID)
        switch await callProbe(Self.probeOnlyJS, webView: webView) {
        case .snapshot(let snapshot): return snapshot
        case .notReady: return await titleCountWhileNotReady(recipe: recipe, webView: webView)
        case .noFunction: break
        }
        if let source = scriptLoader(account.recipeID), !source.isEmpty {
            switch await callProbe(Self.injectAndProbeJS(source), webView: webView) {
            case .snapshot(let snapshot): return snapshot
            case .notReady: return await titleCountWhileNotReady(recipe: recipe, webView: webView)
            case .noFunction: break
            }
        }
        return await evaluateFallback(recipe: recipe, webView: webView)
    }

    /// What a call to `__jsocialProbeUnread` produced. `notReady` means the function returned
    /// null, threw, or the page could not be evaluated.
    private enum ProbeCall {
        case noFunction
        case notReady
        case snapshot(UnreadSnapshot)
    }

    private static let noFunctionMarker = "__jsocial:no-probe"

    private static let callProbeBody = """
    if (typeof window.__jsocialProbeUnread !== 'function') return '\(noFunctionMarker)';
    try {
      var r = window.__jsocialProbeUnread();
      return (r == null) ? null : JSON.stringify(r);
    } catch (e) { return null; }
    """

    /// Call already-installed `__jsocialProbeUnread` without re-injecting recipe source.
    private static let probeOnlyJS = "(function(){\n\(callProbeBody)\n})();"

    private static func injectAndProbeJS(_ source: String) -> String {
        "(function(){\ntry {\n\(source)\n} catch (e) {}\n\(callProbeBody)\n})();"
    }

    private func callProbe(_ js: String, webView: WKWebView) async -> ProbeCall {
        guard let result = try? await webView.evaluateJavaScript(js) else { return .notReady }
        if let marker = result as? String, marker == Self.noFunctionMarker { return .noFunction }
        return UnreadSnapshot.parseJSONString(result).map(ProbeCall.snapshot) ?? .notReady
    }

    /// A probe that is not ready keeps the badge, unless the recipe's `unread.titleRegex` reads a
    /// count above zero from the title: that count is reported alone, without sender, preview or
    /// `activityKey`. Selectors are never used here.
    private func titleCountWhileNotReady(recipe: Recipe, webView: WKWebView) async -> UnreadSnapshot? {
        guard let titleRegex = recipe.unread.titleRegex,
              let title = await evalJSON(Self.fallbackJS(titleRegex: titleRegex, selectors: []), webView: webView),
              title.count > 0
        else { return nil }
        return UnreadSnapshot(count: title.count)
    }

    private func evaluateFallback(recipe: Recipe, webView: WKWebView) async -> UnreadSnapshot? {
        await evalJSON(
            Self.fallbackJS(titleRegex: recipe.unread.titleRegex, selectors: recipe.unread.selectors),
            webView: webView
        )
    }

    static func fallbackJS(titleRegex: String?, selectors: [String]) -> String {
        let regexLiteral: String
        if let titleRegex {
            regexLiteral = JSLiteral.string(titleRegex)
        } else {
            regexLiteral = "null"
        }
        let selectorsJSON = JSLiteral.stringArray(selectors)
        return """
        (function(){
          try {
            var count = 0;
            var title = document.title || '';
            var titleRegex = \(regexLiteral);
            var selectors = \(selectorsJSON);
            var titleMatched = false;
            if (titleRegex) {
              var m = title.match(new RegExp(titleRegex));
              if (m && m[1]) {
                count = parseInt(m[1], 10) || 0;
                titleMatched = true;
              }
            }
            if (!titleMatched) {
              var seen = new Set();
              for (var i = 0; i < selectors.length; i++) {
                var nodes = document.querySelectorAll(selectors[i]);
                for (var j = 0; j < nodes.length; j++) {
                  if (seen.has(nodes[j])) continue;
                  seen.add(nodes[j]);
                  var t = (nodes[j].getAttribute('aria-label') || nodes[j].textContent || '').trim();
                  var n = parseInt(t.replace(/[^0-9]/g, ''), 10);
                  if (!isNaN(n) && n > 0) count += n;
                }
              }
            }
            var snapshot = { count: count, sender: null, preview: null };
            var pageRead = document.readyState === 'complete' && title.trim() !== '' &&
              (!!titleRegex || selectors.length > 0);
            if (count === 0 && pageRead) snapshot.activityKey = '';
            return JSON.stringify(snapshot);
          } catch (e) { return null; }
        })();
        """
    }

    private func evalJSON(_ js: String, webView: WKWebView) async -> UnreadSnapshot? {
        do {
            let result = try await webView.evaluateJavaScript(js)
            return UnreadSnapshot.parseJSONString(result)
        } catch {
            return nil
        }
    }
}

enum JSLiteral {
    static func string(_ value: String) -> String {
        // JSONSerialization requires array/dict top-level — wrap then unwrap.
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              var text = String(data: data, encoding: .utf8),
              text.count >= 2
        else { return "\"\"" }
        text.removeFirst()
        text.removeLast()
        return text
    }

    static func stringArray(_ values: [String]) -> String {
        let data = try? JSONSerialization.data(withJSONObject: values)
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }
}
