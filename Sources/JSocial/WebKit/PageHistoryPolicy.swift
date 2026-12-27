import Foundation

/// The Back history of a page that was torn down, kept in memory until the page is built again.
struct SavedPageHistory {
    /// `WKWebView.interactionState`.
    let state: Any
    /// The address the history ends on.
    let url: URL
}

enum PageHistoryPolicy {
    /// Only a page with somewhere to go back to has history worth keeping.
    /// Background check pages are not the user's and never count.
    static func keeps(isEphemeral: Bool, canGoBack: Bool, url: URL?) -> Bool {
        !isEphemeral && canGoBack && url != nil
    }

    /// History is put back only when the page reopens at the address that history ends on.
    static func restores(savedURL: URL?, loadURL: URL, isEphemeral: Bool) -> Bool {
        !isEphemeral && savedURL == loadURL
    }
}
