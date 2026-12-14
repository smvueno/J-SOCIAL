import Foundation
import WebKit

/// Allowlisted message handler: only `jsocialUnread` with
/// `{count, sender?, preview?, activityKey?, dump?}` (matches `UnreadSnapshot` parser).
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
        guard message.name == Self.name else { return }
        guard let snapshot = UnreadSnapshot.parseJSONObject(message.body)
            ?? UnreadSnapshot.parseJSONString(message.body)
        else { return }
        guard let webView = message.webView,
              let accountID = accountIDForWebView(webView)
        else { return }
        onSnapshot?(accountID, snapshot)
    }
}
