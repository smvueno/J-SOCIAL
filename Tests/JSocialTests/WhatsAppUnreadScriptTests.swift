import Foundation
import Testing
import WebKit
@testable import JSocial

/// Runs the bundled WhatsApp `unread.js` against a small static chat list.
@Suite("WhatsAppUnreadScript")
@MainActor
struct WhatsAppUnreadScriptTests {
    private static let page = """
    <html><head><title>(2) WhatsApp</title></head><body style="margin:0">
    <div id="side" style="width:400px">
      <div contenteditable="true" id="search"></div>
      <div role="tablist">
        <button role="tab" aria-selected="true">All</button>
        <button role="tab" aria-selected="false">Groups</button>
      </div>
      <div id="pane-side" style="height:500px">
        <div role="row"><span data-icon="archived"></span><span title="Archived">Archived</span>
          <span aria-label="3 unread chats">3</span></div>
        <div role="row"><span title="Ada">Ada</span>
          <div data-testid="cell-frame-secondary"><span title="Hi">Hi</span></div>
          <span aria-label="2 unread messages">2</span></div>
        <div role="row"><span title="Bea">Bea</span>
          <div data-testid="cell-frame-secondary"><span title="Ok">Ok</span></div></div>
      </div>
    </div>
    </body></html>
    """

    private static let mainSnapshot =
        #"{"count":2,"sender":"Ada","preview":"Hi","activityKey":"Ada=Hi"}"#

    private static func load() async throws -> WKWebView {
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        try await TestWebPage.load(page, in: webView, baseURL: URL(string: "https://web.whatsapp.com/"))
        let source = try String(
            contentsOf: TestSupport.sourceRecipesDirectory()
                .appendingPathComponent("whatsApp/unread.js", isDirectory: false),
            encoding: .utf8
        )
        _ = try await webView.evaluateJavaScript(source + "\n0;")
        return webView
    }

    private static func probe(_ webView: WKWebView, after change: String = "") async throws -> String? {
        try await webView.evaluateJavaScript(
            change + "\nJSON.stringify(window.__jsocialProbeUnread());"
        ) as? String
    }

    /// Unread archived chats in the Archived view; the main list underneath is unchanged.
    private static let openArchived = """
    var drawer = document.createElement('div');
    drawer.style.cssText = 'position:absolute;left:0;top:0;width:400px;height:600px;background:#fff';
    drawer.innerHTML = '<div role="row"><span title="Cy">Cy</span><span aria-label="4 unread messages">4</span></div>';
    document.body.appendChild(drawer);
    """

    @Test
    func archivedEntryRowIsIgnored() async throws {
        let webView = try await Self.load()
        #expect(try await Self.probe(webView) == Self.mainSnapshot)
    }

    @Test
    func archivedViewRepeatsLastMainListSnapshot() async throws {
        let webView = try await Self.load()
        _ = try await Self.probe(webView)
        #expect(try await Self.probe(webView, after: Self.openArchived) == Self.mainSnapshot)
    }

    @Test
    func archivedViewBeforeAnyMainListReturnsNull() async throws {
        let webView = try await Self.load()
        #expect(try await Self.probe(webView, after: Self.openArchived) == "null")
    }

    @Test
    func searchAndFilterRepeatLastMainListSnapshot() async throws {
        let webView = try await Self.load()
        _ = try await Self.probe(webView)
        let search = """
        document.getElementById('search').textContent = 'zz';
        document.querySelector('#pane-side').innerHTML = '';
        """
        #expect(try await Self.probe(webView, after: search) == Self.mainSnapshot)

        let filter = """
        document.getElementById('search').textContent = '';
        var tabs = document.querySelectorAll('[role="tab"]');
        tabs[0].setAttribute('aria-selected', 'false');
        tabs[1].setAttribute('aria-selected', 'true');
        """
        #expect(try await Self.probe(webView, after: filter) == Self.mainSnapshot)
    }
}
