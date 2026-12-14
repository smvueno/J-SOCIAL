import Foundation
import WebKit

struct WebViewSlot {
    let accountID: UUID
    let webView: WKWebView
    var loadState: AccountLoadState
    var lastAccessedAt: Date
    /// True when created for a scheduled background check (not user-selected).
    var isEphemeral: Bool
    /// UI may fade the page in before `loadState == .loaded` (didCommit + short delay).
    var isContentRevealReady: Bool
}
