import Foundation
import WebKit

/// Loads static HTML into a test web view and waits for `didFinish`.
@MainActor
enum TestWebPage {
    static func loadBlank(_ webView: WKWebView) async throws {
        try await load("<html><head></head><body></body></html>", in: webView)
    }

    static func load(_ html: String, in webView: WKWebView, baseURL: URL? = nil) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let nav = FinishWaiter(cont)
            webView.navigationDelegate = nav
            objc_setAssociatedObject(webView, &FinishWaiter.key, nav, .OBJC_ASSOCIATION_RETAIN)
            webView.loadHTMLString(html, baseURL: baseURL)
        }
    }
}

@MainActor
private final class FinishWaiter: NSObject, WKNavigationDelegate {
    static var key: UInt8 = 0
    private var cont: CheckedContinuation<Void, Error>?

    init(_ cont: CheckedContinuation<Void, Error>) {
        self.cont = cont
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        cont?.resume()
        cont = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        cont?.resume(throwing: error)
        cont = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        cont?.resume(throwing: error)
        cont = nil
    }
}
