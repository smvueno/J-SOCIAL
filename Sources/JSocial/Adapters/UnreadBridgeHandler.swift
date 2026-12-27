import Foundation
import WebKit

/// Allowlisted message handler, main frame only: `jsocialUnread` with
/// `{count, sender?, preview?, activityKey?}` (matches `UnreadSnapshot` parser; other keys are ignored).
final class UnreadBridgeHandler: NSObject, WKScriptMessageHandler {
    static let name = "jsocialUnread"

    var onSnapshot: ((UUID, UnreadSnapshot) -> Void)?
    private let accountIDForWebView: (WKWebView) -> UUID?

    init(accountIDForWebView: @escaping (WKWebView) -> UUID?) {
        self.accountIDForWebView = accountIDForWebView
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == Self.name, message.frameInfo.isMainFrame else { return }
        guard let snapshot = UnreadSnapshot.parseJSONObject(message.body)
            ?? UnreadSnapshot.parseJSONString(message.body)
        else { return }
        guard let webView = message.webView,
              let accountID = accountIDForWebView(webView)
        else { return }
        onSnapshot?(accountID, snapshot)
    }
}
