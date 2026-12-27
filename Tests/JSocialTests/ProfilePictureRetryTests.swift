import Foundation
import Testing
import WebKit
@testable import JSocial

@Suite("ProfilePictureRetry", .timeLimit(.minutes(1)))
@MainActor
struct ProfilePictureRetryTests {
    private static func sharedWatchSource() throws -> String {
        let url = TestSupport.sourceRecipesDirectory()
            .appendingPathComponent("_shared/profile-picture.js", isDirectory: false)
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test
    func rejectionReArmsCaptureABoundedNumberOfTimes() async throws {
        let webView = WKWebView()
        try await TestWebPage.loadBlank(webView)
        _ = try await webView.evaluateJavaScript(try Self.sharedWatchSource() + "\n0;")
        let rearmed = try await webView.evaluateJavaScript(
            """
            (function(){
              var out = [];
              for (var i = 0; i < 5; i++) {
                window.__jsocialProfileCaptured = true;
                window.__jsocialProfileRejected();
                out.push(window.__jsocialProfileCaptured === false);
              }
              return JSON.stringify(out);
            })();
            """
        ) as? String
        #expect(rearmed == "[true,true,true,false,false]")
    }

    @Test
    func manualResetAllowsRetriesAgain() async throws {
        let webView = WKWebView()
        try await TestWebPage.loadBlank(webView)
        _ = try await webView.evaluateJavaScript(try Self.sharedWatchSource() + "\n0;")
        let rearmed = try await webView.evaluateJavaScript(
            """
            (function(){
              for (var i = 0; i < 4; i++) {
                window.__jsocialProfileCaptured = true;
                window.__jsocialProfileRejected();
              }
              window.__jsocialResetProfileWatch();
              window.__jsocialProfileCaptured = true;
              window.__jsocialProfileRejected();
              return window.__jsocialProfileCaptured === false;
            })();
            """
        ) as? Bool
        #expect(rearmed == true)
    }

    @Test
    func bridgeTellsPageWhenPictureIsRejected() async throws {
        let handler = ProfilePictureBridgeHandler(accountIDForWebView: { _ in UUID() })
        var captured = 0
        handler.onCaptured = { _, _ in captured += 1 }
        let config = WKWebViewConfiguration()
        config.userContentController.add(handler, name: ProfilePictureBridgeHandler.name)
        let signal = RejectSignal()
        config.userContentController.add(signal, name: "rejected")
        let webView = WKWebView(frame: .zero, configuration: config)
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            signal.onMessage = { cont.resume() }
            webView.loadHTMLString(
                """
                <html><head><script>
                window.__jsocialProfileRejected = function () {
                  webkit.messageHandlers.rejected.postMessage(1);
                };
                webkit.messageHandlers.\(ProfilePictureBridgeHandler.name)
                  .postMessage({ dataURL: 'data:image/png;base64,PHN2Zy8+' });
                </script></head><body></body></html>
                """,
                baseURL: nil
            )
        }
        #expect(captured == 0)
    }
}

@MainActor
private final class RejectSignal: NSObject, WKScriptMessageHandler {
    var onMessage: (() -> Void)?

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        onMessage?()
        onMessage = nil
    }
}
