import Foundation
import Testing
import WebKit
@testable import JSocial

/// Runs the real `_shared/profile-picture.js` in a web view with a stub recipe.
@Suite("ProfilePictureCaptureScript")
@MainActor
struct ProfilePictureCaptureScriptTests {
    private static let tinyPNG =
        "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="

    @Test
    func manualCapturePostsDataURLAndPassesOptions() async throws {
        let page = try await CapturePage.make(recipe: """
        window.__jsocialFetchProfilePicture = async function (opts) {
          window.__seenOpts = opts;
          return '\(Self.tinyPNG)';
        };
        """)
        let status = try await page.captureNow()
        #expect(status == "ok-data")
        #expect(page.posted == [Self.tinyPNG])
        let openDrawer = try await page.webView.evaluateJavaScript("window.__seenOpts.openDrawer")
        #expect(openDrawer as? Bool == true)
        let captured = try await page.webView.evaluateJavaScript("window.__jsocialProfileCaptured")
        #expect(captured as? Bool == true)
    }

    @Test
    func manualCaptureWithoutRecipeReportsNoFunction() async throws {
        let page = try await CapturePage.make(recipe: "")
        #expect(try await page.captureNow() == "no-fn")
        #expect(page.posted.isEmpty)
    }

    @Test
    func blockedPageFetchFallsBackToPostingTheURL() async throws {
        let page = try await CapturePage.make(recipe: """
        window.fetch = function () { return Promise.reject(new Error('cors')); };
        window.__jsocialUpgradeAvatarURL = function (u) { return u; };
        window.__jsocialFetchProfilePicture = async function () {
          return 'https://cdn.example.com/me.jpg';
        };
        """)
        #expect(try await page.captureNow() == "ok-url:cors")
        #expect(page.posted == ["https://cdn.example.com/me.jpg"])
    }

    @Test
    func nonHTTPResultIsNotPosted() async throws {
        let page = try await CapturePage.make(recipe: """
        window.__jsocialFetchProfilePicture = async function () { return 'javascript:alert(1)'; };
        """)
        #expect(try await page.captureNow() == "bad-url")
        #expect(page.posted.isEmpty)
    }
}

@MainActor
private final class CapturePage: NSObject, WKScriptMessageHandler {
    let webView: WKWebView
    private(set) var posted: [String] = []

    private init(recipe: String) throws {
        let controller = WKUserContentController()
        let sharedURL = TestSupport.sourceRecipesDirectory()
            .appendingPathComponent("_shared/profile-picture.js")
        let shared = try String(contentsOf: sharedURL, encoding: .utf8)
        controller.addUserScript(
            WKUserScript(source: shared + "\n" + recipe, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        controller.add(self, name: ProfilePictureBridgeHandler.name)
    }

    static func make(recipe: String) async throws -> CapturePage {
        let page = try CapturePage(recipe: recipe)
        try await TestWebPage.load(
            "<html><body></body></html>",
            in: page.webView,
            baseURL: URL(string: "https://example.com/")
        )
        return page
    }

    /// Same call the app makes for a manual re-fetch.
    func captureNow() async throws -> String? {
        let status = try await webView.callAsyncJavaScript(
            "if (typeof window.__jsocialCaptureProfileNow !== 'function') return 'no-fn';"
                + "return await window.__jsocialCaptureProfileNow({ openDrawer: true });",
            arguments: [:],
            in: nil,
            contentWorld: .page
        )
        _ = try await webView.evaluateJavaScript("0")
        return status as? String
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let value = body["dataURL"] as? String else { return }
        posted.append(value)
    }
}
