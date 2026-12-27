import Foundation

/// When to wait for SPA readiness before unread probe — service-agnostic.
enum ProbeReadyPolicy {
    static let settledPageWait: Duration = .seconds(4)
    static let freshLoadWait: Duration = .seconds(60)

    /// How long to wait for `__jsocialReady` before probing; `nil` probes at once.
    /// Only a recipe's own `unread.js` defines the hook. A page that already finished loading
    /// gets a short wait so one never-ready tab cannot hold up the other accounts' checks.
    static func readyWait(recipeHasOwnUnreadScript: Bool, followsFreshLoad: Bool) -> Duration? {
        guard recipeHasOwnUnreadScript else { return nil }
        return followsFreshLoad ? freshLoadWait : settledPageWait
    }

    /// Recipes define `window.__jsocialReady()`; missing hook → don't block.
    static let evaluateJS = """
    (function(){
      try {
        if (typeof window.__jsocialReady === 'function') return !!window.__jsocialReady();
        return true;
      } catch (e) { return false; }
    })();
    """
}
