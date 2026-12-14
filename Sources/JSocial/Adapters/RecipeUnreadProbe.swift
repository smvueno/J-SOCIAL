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
        if let fromScript = await evaluateRecipeScript(recipeID: account.recipeID, webView: webView) {
            return fromScript
        }
        return await evaluateFallback(recipe: recipe, webView: webView)
    }

    /// Call already-installed `__jsocialProbeUnread` without re-injecting recipe source.
    private static let probeOnlyJS = """
    (function(){
      try {
        if (typeof window.__jsocialProbeUnread !== 'function') return null;
        var r = window.__jsocialProbeUnread();
        return (r == null) ? null : JSON.stringify(r);
      } catch (e) { return null; }
    })();
    """

    private func evaluateRecipeScript(recipeID: String, webView: WKWebView) async -> UnreadSnapshot? {
        if let existing = await evalJSON(Self.probeOnlyJS, webView: webView) {
            return existing
        }
        guard let source = scriptLoader(recipeID), !source.isEmpty else { return nil }
        let js = """
        (function(){
          try {
            \(source)
            if (typeof window.__jsocialProbeUnread !== 'function') return null;
            var r = window.__jsocialProbeUnread();
            return (r == null) ? null : JSON.stringify(r);
          } catch (e) { return null; }
        })();
        """
        return await evalJSON(js, webView: webView)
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
            if (titleRegex) {
              var m = title.match(new RegExp(titleRegex));
              if (m && m[1]) count = parseInt(m[1], 10) || 0;
            }
            var selectors = \(selectorsJSON);
            for (var i = 0; i < selectors.length; i++) {
              var nodes = document.querySelectorAll(selectors[i]);
              for (var j = 0; j < nodes.length; j++) {
                var t = (nodes[j].getAttribute('aria-label') || nodes[j].textContent || '').trim();
                var n = parseInt(t.replace(/[^0-9]/g, ''), 10);
                if (!isNaN(n) && n > 0) count += n;
              }
            }
            return JSON.stringify({ count: count, sender: null, preview: null });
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
