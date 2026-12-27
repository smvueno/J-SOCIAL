import Foundation
import WebKit

struct WebViewSlot {
    let accountID: UUID
    let webView: WKWebView
    var loadState: AccountLoadState
    var lastAccessedAt: Date
    /// Idle-cool clock: set when the slot is created or stops being the one on screen.
    /// Background checks and probes leave it alone.
    var idleSince: Date
    /// True when created for a scheduled background check (not user-selected).
    var isEphemeral: Bool
    /// UI may fade the page in before `loadState == .loaded` (didCommit + short delay).
    var isContentRevealReady: Bool
}
