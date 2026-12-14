import Foundation

/// Pure rules for when the branded loading cover may fade into page content.
enum ContentRevealPolicy {
    /// Short minimum cover so cold opens do not flash white before paint.
    static let minimumCoverDelay: Duration = .milliseconds(200)

    /// Ready-enough once navigation committed a usable (non-blank) URL.
    static func shouldReveal(url: URL?, alreadyReady: Bool) -> Bool {
        guard !alreadyReady else { return false }
        return !DeadWebViewHeuristics.looksUnusable(url: url)
    }
}
