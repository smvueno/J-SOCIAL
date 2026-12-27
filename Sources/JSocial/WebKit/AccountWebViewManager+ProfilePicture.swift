import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    /// Manually run the shared capture (`__jsocialCaptureProfileNow`) on the live
    /// web view for the given account. No-op if the slot isn't loaded.
    /// WhatsApp may open the profile drawer once (`openDrawer: true`) so the
    /// own avatar is reachable without reading the chat list.
    func evaluateProfilePictureScript(for accountID: UUID) async {
        guard let webView = slots[accountID]?.webView else { return }
        let label = Self.label(for: accountID)
        let body = """
        if (typeof window.__jsocialCaptureProfileNow !== 'function') return 'no-fn';
        return await window.__jsocialCaptureProfileNow({ openDrawer: true });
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

    /// A captured picture was not saved (for example Gmail's letter avatar under
    /// `minProfilePictureBytes`): log why and let the page try again.
    func rejectProfilePicture(for accountID: UUID, reason: String, byteCount: Int) {
        Self.reportProfileRejection(
            in: slots[accountID]?.webView,
            accountID: accountID,
            reason: reason,
            byteCount: byteCount
        )
    }

    /// The one place a dropped picture is logged (category and byte count only)
    /// and the page's shared watch is told to retry (bounded there).
    static func reportProfileRejection(in webView: WKWebView?, accountID: UUID, reason: String, byteCount: Int) {
        appendSharedDebugLog("profile-reject \(label(for: accountID))\t\(reason) bytes=\(byteCount)")
        webView?.evaluateJavaScript(profileRejectedJS, completionHandler: nil)
    }

    static let profileRejectedJS =
        "if (typeof window.__jsocialProfileRejected === 'function') window.__jsocialProfileRejected(); 0;"

    private static func label(for accountID: UUID) -> String {
        accountID.uuidString.prefix(8).description
    }
}
