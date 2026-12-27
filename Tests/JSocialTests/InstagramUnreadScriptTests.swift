import Foundation
import Testing
import WebKit
@testable import JSocial

/// Runs the bundled Instagram `unread.js` against a small static inbox.
@Suite("InstagramUnreadScript")
@MainActor
struct InstagramUnreadScriptTests {
    private static let inbox = """
    <html><head><title>(1) Inbox • Direct</title></head><body>
    <a href="/direct/t/1/"><div><span style="font-weight:700">Ada</span></div>
      <div><span style="font-weight:700">See you soon</span></div><div>2h</div></a>
    <a href="/direct/t/2/"><div><span>Bea</span></div><div><span>Thanks</span></div><div>3d</div></a>
    <a href="/direct/t/3/"><h3>Cy</h3><div><span>Ok</span></div><div>1w</div></a>
    </body></html>
    """

    private static let mobileInbox = """
    <html><head><title>Inbox • Direct</title></head><body>
    <div role="listitem"><h3>Ada</h3><div><span>See you soon</span></div><div>2h</div></div>
    <div role="listitem"><div><span>Bea</span></div><div><span>Thanks</span></div><div>3d</div></div>
    </body></html>
    """

    /// Every row looks unread (bold, with a time); only Bea's last message is from the other side.
    private static let ownLastMessageInbox = """
    <html><head><title>(1) Inbox • Direct</title></head><body>
    <a href="/direct/t/1/"><div><span style="font-weight:700">Alex</span></div>
      <div><span style="font-weight:700">Some Display Subtitle: You: Yes that is the same spot!</span></div><div>1m</div></a>
    <a href="/direct/t/2/"><div><span style="font-weight:700">Bea</span></div>
      <div><span style="font-weight:700">Thanks</span></div><div>3d</div></a>
    <a href="/direct/t/3/"><div><span style="font-weight:700">Dan</span></div>
      <div><span style="font-weight:700">You: Ok</span></div><div>·</div><div>2h</div></a>
    <a href="/direct/t/4/"><div><span style="font-weight:700">Kei</span></div>
      <div><span style="font-weight:700">あなた: また明日</span></div><div>1w</div></a>
    </body></html>
    """

    private static func load(_ html: String, path: String) async throws -> WKWebView {
        let webView = WKWebView()
        try await TestWebPage.load(html, in: webView, baseURL: URL(string: "https://www.instagram.com\(path)"))
        let source = try String(
            contentsOf: TestSupport.sourceRecipesDirectory()
                .appendingPathComponent("instagram/unread.js", isDirectory: false),
            encoding: .utf8
        )
        _ = try await webView.evaluateJavaScript(source + "\n0;")
        return webView
    }

    private static func probe(_ html: String, path: String) async throws -> String? {
        let webView = try await load(html, path: path)
        return try await webView.evaluateJavaScript(
            "JSON.stringify(window.__jsocialProbeUnread())"
        ) as? String
    }

    @Test
    func inboxSnapshotIsStable() async throws {
        let json = try await Self.probe(Self.inbox, path: "/direct/inbox/")
        #expect(json == #"{"count":1,"sender":"Ada","preview":"See you soon","activityKey":"Ada=See you soon\nCy=Ok"}"#)
    }

    @Test
    func threadPageSnapshotIsStable() async throws {
        let json = try await Self.probe(Self.inbox, path: "/direct/t/9/")
        #expect(json == #"{"count":1,"sender":"Ada","preview":"See you soon","activityKey":"Ada=See you soon\nCy=Ok"}"#)
    }

    @Test
    func mobileInboxSnapshotIsStable() async throws {
        let json = try await Self.probe(Self.mobileInbox, path: "/direct/inbox/")
        #expect(json == #"{"count":1,"sender":"Ada","preview":"See you soon","activityKey":"Ada=See you soon"}"#)
    }

    @Test
    func rowsEndingWithOwnMessageAreNeverUnread() async throws {
        let json = try await Self.probe(Self.ownLastMessageInbox, path: "/direct/t/1/")
        #expect(json == #"{"count":1,"sender":"Bea","preview":"Thanks","activityKey":"Bea=Thanks"}"#)
    }

    @Test
    func boldStyleIsReadOncePerRowPerProbe() async throws {
        let webView = try await Self.load(Self.mobileInbox, path: "/direct/inbox/")
        let result = try await webView.evaluateJavaScript(
            """
            (function(){
              var nodes = 0;
              document.querySelectorAll('[role="listitem"]').forEach(function (row) {
                nodes += row.querySelectorAll('span, div, h2, h3, a').length;
              });
              var calls = 0;
              var original = window.getComputedStyle;
              window.getComputedStyle = function (el) { calls += 1; return original.call(window, el); };
              window.__jsocialProbeUnread();
              window.getComputedStyle = original;
              return calls <= nodes;
            })();
            """
        ) as? Bool
        #expect(result == true)
    }
}
