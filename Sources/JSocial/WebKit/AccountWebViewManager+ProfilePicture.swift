import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    /// Manually fire the recipe's `__jsocialFetchProfilePicture()` on the live
    /// web view for the given account. No-op if the slot isn't loaded.
    /// WhatsApp may open the profile drawer once (`openDrawer: true`) so the
    /// own avatar is reachable without reading the chat list.
    func evaluateProfilePictureScript(for accountID: UUID) async {
        guard let webView = slots[accountID]?.webView else { return }
        let label = accountStoreLabel(for: accountID)
        if let dumpAny = try? await webView.evaluateJavaScript(
            "(typeof window.__jsocialDumpProfileCandidates==='function') ? window.__jsocialDumpProfileCandidates() : null"
        ), let dump = dumpAny as? String, !dump.isEmpty {
            Self.appendSharedDebugLog("profile-dump \(label)\tchars=\(dump.count)")
        }
        // Fetch image bytes in-page (cookies). Use callAsyncJavaScript so `await` works.
        let body = """
        if (typeof window.__jsocialResetProfileWatch === 'function') {
          window.__jsocialResetProfileWatch();
        }
        if (typeof window.__jsocialFetchProfilePicture !== 'function') return 'no-fn';
        var result = await window.__jsocialFetchProfilePicture({ openDrawer: true });
        if (!result) return 'no-url';
        var original = String(result);
        var value = original;
        // Same rules as shared auto-watch: call recipe hook for http(s).
        // WA CDN quirks live in whatsApp/profilePicture.js (identity override).
        if (
          value.indexOf('data:image/') !== 0 &&
          typeof window.__jsocialUpgradeAvatarURL === 'function' &&
          /^https?:\\/\\//i.test(value)
        ) {
          value = window.__jsocialUpgradeAvatarURL(value);
        }
        if (!window.webkit || !webkit.messageHandlers || !webkit.messageHandlers.jsocialProfile) {
          return 'no-bridge';
        }
        function post(dataURL) {
          webkit.messageHandlers.jsocialProfile.postMessage({ dataURL: dataURL });
          window.__jsocialProfileCaptured = true;
        }
        if (value.indexOf('data:image/') === 0) {
          post(value);
          return 'ok-data';
        }
        if (!/^https?:\\/\\//i.test(value)) return 'bad-url';
        async function toDataURL(url) {
          var resp = await fetch(url, { credentials: 'include' });
          if (!resp.ok) throw new Error('http-' + resp.status);
          var blob = await resp.blob();
          return await new Promise(function (resolve, reject) {
            var reader = new FileReader();
            reader.onloadend = function () { resolve(String(reader.result)); };
            reader.onerror = function () { reject(new Error('read')); };
            reader.readAsDataURL(blob);
          });
        }
        var tried = [value];
        if (original !== value) tried.push(original);
        var lastErr = '';
        for (var i = 0; i < tried.length; i++) {
          try {
            var dataURL = await toDataURL(tried[i]);
            post(dataURL);
            return i === 0 ? 'ok-fetch' : 'ok-fetch-fallback';
          } catch (e) {
            lastErr = (e && e.message) ? e.message : String(e);
          }
        }
        // CDN often blocks page fetch (CORS) while <img> still loads — Swift downloads the URL.
        post(original);
        return 'ok-url:' + lastErr;
        """
        do {
            let status = try await webView.callAsyncJavaScript(
                body,
                arguments: [:],
                in: nil,
                contentWorld: .page
            )
            Self.appendSharedDebugLog("profile-fetch \(label)\t\(String(describing: status ?? "nil"))")
        } catch {
            Self.appendSharedDebugLog("profile-fetch \(label)\terr=\(error.localizedDescription)")
        }
    }

    private func accountStoreLabel(for accountID: UUID) -> String {
        accountID.uuidString.prefix(8).description
    }
}
