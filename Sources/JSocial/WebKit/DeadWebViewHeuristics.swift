import Foundation

/// Detects WKWebView shells that will paint as a blank white page.
enum DeadWebViewHeuristics {
    /// True when the view has no real page (process death, cancelled load, about:blank).
    static func looksUnusable(url: URL?) -> Bool {
        guard let url else { return true }
        let absolute = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        if absolute.isEmpty { return true }
        // Percent-encoding can turn `about:blank#` into `about:blank%23`.
        let decoded = (absolute.removingPercentEncoding ?? absolute)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if decoded == "about:blank" { return true }
        if decoded.hasPrefix("about:blank#") { return true }
        return false
    }
}
