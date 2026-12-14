import Foundation
import WebKit

/// Hook for service adapters to read unread after a page load / scheduled check.
@MainActor
protocol UnreadProbe: AnyObject {
    func probeUnread(account: Account, webView: WKWebView) async -> UnreadSnapshot?
}
