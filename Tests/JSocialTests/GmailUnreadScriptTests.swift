import Foundation
import Testing
import WebKit
@testable import JSocial

/// Runs the bundled Gmail `unread.js` against a small static inbox.
@Suite("GmailUnreadScript")
@MainActor
struct GmailUnreadScriptTests {
    private static func row(_ id: Int, _ sender: String, _ subject: String, unread: Bool = true) -> String {
        """
        <tr class="zA\(unread ? " zE" : "")"><td><span email="\(sender)@x" name="\(sender)">\(sender)</span></td>
        <td><span data-thread-id="#thread-f:\(id)">\(subject)</span></td></tr>
        """
    }

    /// Primary is showing; an Updates list visited earlier stays mounted but hidden.
    private static let page = """
    <html><head><title>Inbox (3) - me@x - Gmail</title></head><body>
    <div role="main">
      <div id="primary"><table>\(row(1, "Ada", "Lunch"))\(row(2, "Bea", "Plans"))\(row(3, "Cy", "Old", unread: false))</table></div>
      <div id="updates" style="display:none"><table>\(row(9, "Shop", "Receipt"))</table></div>
    </div>
    </body></html>
    """

    private static let primarySnapshot =
        ##"{"count":3,"sender":"Ada","preview":"Lunch","activityKey":"#thread-f:1\tAda=Lunch\n#thread-f:2\tBea=Plans"}"##

    private static func load() async throws -> WKWebView {
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        try await TestWebPage.load(page, in: webView, baseURL: URL(string: "https://mail.google.com/mail/u/0/"))
        let source = try String(
            contentsOf: TestSupport.sourceRecipesDirectory()
                .appendingPathComponent("gmail/unread.js", isDirectory: false),
            encoding: .utf8
        )
        _ = try await webView.evaluateJavaScript(source + "\n0;")
        return webView
    }

    private static func probe(_ webView: WKWebView, after change: String) async throws -> String? {
        try await webView.evaluateJavaScript(
            change + "\nJSON.stringify(window.__jsocialProbeUnread());"
        ) as? String
    }

    @Test
    func hiddenCategoryListIsIgnored() async throws {
        let webView = try await Self.load()
        #expect(try await Self.probe(webView, after: "location.hash = 'inbox';") == Self.primarySnapshot)
    }

    @Test
    func categoryTabReturnsNull() async throws {
        let webView = try await Self.load()
        let json = try await Self.probe(webView, after: "location.hash = 'category/updates';")
        #expect(json == "null")
    }

    @Test
    func openThreadReturnsNull() async throws {
        let webView = try await Self.load()
        let json = try await Self.probe(webView, after: "location.hash = 'inbox/FMfcgz';")
        #expect(json == "null")
    }

    /// Back from a thread: hash says Inbox before the list is shown again.
    @Test
    func hiddenListAfterBackReturnsNull() async throws {
        let webView = try await Self.load()
        let back = """
        location.hash = 'inbox';
        document.getElementById('primary').style.display = 'none';
        """
        #expect(try await Self.probe(webView, after: back) == "null")
    }
}
