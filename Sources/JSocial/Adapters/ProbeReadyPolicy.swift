import Foundation

/// When to wait for SPA readiness before unread probe — service-agnostic.
enum ProbeReadyPolicy {
    /// Wait only when an unread adapter script is present.
    static func shouldAwaitReady(unreadScriptSource: String?) -> Bool {
        guard let unreadScriptSource, !unreadScriptSource.isEmpty else { return false }
        return true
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
