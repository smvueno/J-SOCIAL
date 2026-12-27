import Foundation
import Testing
import WebKit
@testable import JSocial

/// An embedded frame posts first; only the main frame's later message may arrive.
@Suite("BridgeFrameGuard", .timeLimit(.minutes(1)))
@MainActor
struct BridgeFrameGuardTests {
    private static func page(handler: String, frameBody: String, mainBody: String) -> String {
        """
        <html><head></head><body>
        <iframe srcdoc="<script>webkit.messageHandlers.\(handler).postMessage(\(frameBody));</script>"
          onload="webkit.messageHandlers.\(handler).postMessage(\(mainBody));"></iframe>
        </body></html>
        """
    }

    @Test
    func unreadBridgeIgnoresSubFrames() async throws {
        let handler = UnreadBridgeHandler(accountIDForWebView: { _ in UUID() })
        let config = WKWebViewConfiguration()
        config.userContentController.add(handler, name: UnreadBridgeHandler.name)
        let webView = WKWebView(frame: .zero, configuration: config)
        let first: UnreadSnapshot = await withCheckedContinuation { cont in
            var resumed = false
            handler.onSnapshot = { _, snapshot in
                guard !resumed else { return }
                resumed = true
                cont.resume(returning: snapshot)
            }
            webView.loadHTMLString(
                Self.page(handler: UnreadBridgeHandler.name, frameBody: "{count: 99}", mainBody: "{count: 1}"),
                baseURL: nil
            )
        }
        #expect(first.count == 1)
    }

    @Test
    func profileBridgeIgnoresSubFrames() async throws {
        let handler = ProfilePictureBridgeHandler(accountIDForWebView: { _ in UUID() })
        let config = WKWebViewConfiguration()
        config.userContentController.add(handler, name: ProfilePictureBridgeHandler.name)
        let webView = WKWebView(frame: .zero, configuration: config)
        let png = "data:image/png;base64,iVBORw0KGgo="
        let jpeg = "data:image/jpeg;base64,/9j/4AAQ"
        let first: Data = await withCheckedContinuation { cont in
            var resumed = false
            handler.onCaptured = { _, data in
                guard !resumed else { return }
                resumed = true
                cont.resume(returning: data)
            }
            webView.loadHTMLString(
                Self.page(
                    handler: ProfilePictureBridgeHandler.name,
                    frameBody: "{dataURL: '\(png)'}",
                    mainBody: "{dataURL: '\(jpeg)'}"
                ),
                baseURL: nil
            )
        }
        #expect([UInt8](first.prefix(3)) == [0xFF, 0xD8, 0xFF])
    }
}
