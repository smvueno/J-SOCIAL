import Foundation

/// Idempotent, reversible leave-tab override for recipe mode `visibility`.
/// Forces Page Visibility + `document.hasFocus()` and fires blur/focus so
/// sites that key off window focus (WhatsApp) treat the tab as unfocused
/// without navigating away. Observers / unread probes stay alive.
enum LeaveVisibilityScript {
    /// Force hidden + unfocused (WhatsApp leave). Reversible via `shownJS`.
    static let hiddenJS = """
    (function () {
      try {
        if (!window.__jsocialVisPatch) {
          var proto = Document.prototype;
          var hiddenDesc = Object.getOwnPropertyDescriptor(proto, 'hidden')
            || Object.getOwnPropertyDescriptor(document, 'hidden');
          var stateDesc = Object.getOwnPropertyDescriptor(proto, 'visibilityState')
            || Object.getOwnPropertyDescriptor(document, 'visibilityState');
          var nativeHiddenGet = hiddenDesc && hiddenDesc.get
            ? hiddenDesc.get.bind(document)
            : function () { return false; };
          var nativeStateGet = stateDesc && stateDesc.get
            ? stateDesc.get.bind(document)
            : function () { return 'visible'; };
          var nativeHasFocus = typeof document.hasFocus === 'function'
            ? document.hasFocus.bind(document)
            : function () { return true; };
          window.__jsocialVisPatch = {
            forced: null,
            nativeHiddenGet: nativeHiddenGet,
            nativeStateGet: nativeStateGet,
            nativeHasFocus: nativeHasFocus
          };
          Object.defineProperty(proto, 'hidden', {
            configurable: true,
            enumerable: true,
            get: function () {
              var p = window.__jsocialVisPatch;
              if (p && p.forced === true) return true;
              if (p && p.forced === false) return false;
              try { return p.nativeHiddenGet(); } catch (e) { return false; }
            }
          });
          Object.defineProperty(proto, 'visibilityState', {
            configurable: true,
            enumerable: true,
            get: function () {
              var p = window.__jsocialVisPatch;
              if (p && p.forced === true) return 'hidden';
              if (p && p.forced === false) return 'visible';
              try { return p.nativeStateGet(); } catch (e) { return 'visible'; }
            }
          });
          Document.prototype.hasFocus = function () {
            var p = window.__jsocialVisPatch;
            if (p && p.forced === true) return false;
            if (p && p.forced === false) return true;
            try { return p.nativeHasFocus(); } catch (e) { return true; }
          };
        }
        var p = window.__jsocialVisPatch;
        if (p.forced === true) {
          return JSON.stringify({ok:true,already:true,state:'hidden'});
        }
        p.forced = true;
        try {
          document.dispatchEvent(new Event('visibilitychange'));
        } catch (e) {}
        try {
          window.dispatchEvent(new Event('blur'));
        } catch (e) {}
        try {
          document.dispatchEvent(new FocusEvent('focusout', {bubbles:true}));
        } catch (e) {
          try { document.dispatchEvent(new Event('focusout', {bubbles:true})); } catch (e2) {}
        }
        try {
          if (document.activeElement && typeof document.activeElement.blur === 'function') {
            document.activeElement.blur();
          }
        } catch (e) {}
        return JSON.stringify({ok:true,state:'hidden'});
      } catch (e) {
        return JSON.stringify({ok:false,why:String(e)});
      }
    })()
    """

    /// Restore visible + focused (WhatsApp reselect). Clears forced hidden.
    static let shownJS = """
    (function () {
      try {
        var p = window.__jsocialVisPatch;
        if (!p) {
          return JSON.stringify({ok:true,noop:true,state:'visible'});
        }
        if (p.forced === false || p.forced === null) {
          p.forced = null;
          return JSON.stringify({ok:true,already:true,state:'visible'});
        }
        p.forced = false;
        try {
          document.dispatchEvent(new Event('visibilitychange'));
        } catch (e) {}
        try {
          window.dispatchEvent(new Event('focus'));
        } catch (e) {}
        try {
          document.dispatchEvent(new FocusEvent('focusin', {bubbles:true}));
        } catch (e) {
          try { document.dispatchEvent(new Event('focusin', {bubbles:true})); } catch (e2) {}
        }
        // Clear force so native getters apply on later navigations.
        p.forced = null;
        return JSON.stringify({ok:true,state:'visible'});
      } catch (e) {
        return JSON.stringify({ok:false,why:String(e)});
      }
    })()
    """

    /// Soft SPA navigation via `location.assign` (escaped absolute URL string).
    static func softAssignJS(url: URL) -> String {
        let escaped = escapeJSSingleQuoted(url.absoluteString)
        return """
        (function () {
          try {
            location.assign('\(escaped)');
            return JSON.stringify({ok:true});
          } catch (e) {
            return JSON.stringify({ok:false,why:String(e)});
          }
        })()
        """
    }

    /// Recipe mode `stay`: call `__jsocialLeaveAway` (injected leave.js). Fallback no-op JSON.
    static let stayAwayJS = """
    (function () {
      try {
        if (typeof window.__jsocialLeaveAway === 'function') {
          return window.__jsocialLeaveAway();
        }
        return JSON.stringify({ok:false,why:'no-leave-away'});
      } catch (e) {
        return JSON.stringify({ok:false,why:String(e)});
      }
    })()
    """

    /// Recipe mode `stay`: call `__jsocialLeaveRestore` (injected leave.js). Fallback no-op JSON.
    static let stayRestoreJS = """
    (function () {
      try {
        if (typeof window.__jsocialLeaveRestore === 'function') {
          return window.__jsocialLeaveRestore();
        }
        return JSON.stringify({ok:true,noop:true,away:false});
      } catch (e) {
        return JSON.stringify({ok:false,why:String(e)});
      }
    })()
    """

    /// Run optional recipe `leave.js` then `__jsocialLeaveOpenConversation(listURL)`.
    /// If the hook is missing, falls through to `location.assign` (same as soft assign).
    /// Used by `navigateToList` + soft style recipes (not Instagram stay).
    static func leaveOpenConversationJS(leaveScriptSource: String?, listURL: URL) -> String {
        let escaped = escapeJSSingleQuoted(listURL.absoluteString)
        let prelude = leaveScriptSource?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let prefix = prelude.isEmpty ? "" : "\(prelude)\n"
        return """
        \(prefix)(function () {
          try {
            if (typeof window.__jsocialLeaveOpenConversation === 'function') {
              return window.__jsocialLeaveOpenConversation('\(escaped)');
            }
            location.assign('\(escaped)');
            return JSON.stringify({ok:true,how:'assign-fallback'});
          } catch (e) {
            return JSON.stringify({ok:false,why:String(e)});
          }
        })()
        """
    }

    private static func escapeJSSingleQuoted(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
    }
}
