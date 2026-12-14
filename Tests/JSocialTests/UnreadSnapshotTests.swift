import Foundation
import Testing
import WebKit
import ObjectiveC
@testable import JSocial

@Suite("UnreadSnapshot")
struct UnreadSnapshotTests {
    @Test
    func parsesJSONObject() {
        let snap = UnreadSnapshot.parseJSONObject([
            "count": 3,
            "sender": "Alice",
            "preview": "Hello there",
        ])
        #expect(snap?.count == 3)
        #expect(snap?.sender == "Alice")
        #expect(snap?.preview == "Hello there")
    }

    @Test
    func parsesJSONString() {
        let snap = UnreadSnapshot.parseJSONString(#"{"count":2,"sender":"Bob","preview":"Hi"}"#)
        #expect(snap?.count == 2)
        #expect(snap?.sender == "Bob")
    }

    @Test
    func notificationBodyPrefersPreview() {
        let snap = UnreadSnapshot(count: 2, sender: "Alice", preview: "Can we meet?")
        #expect(snap.notificationBody == "Alice: Can we meet?")
    }

    @Test
    func notificationBodyKeepsSubjectAndSnippet() {
        let snap = UnreadSnapshot(
            count: 1,
            sender: "Ada",
            preview: "Invoice March — Please find attached the invoice"
        )
        #expect(
            snap.notificationBody
                == "Ada: Invoice March — Please find attached the invoice"
        )
    }

    @Test
    func notificationBodyFallsBackToCount() {
        let snap = UnreadSnapshot(count: 4)
        #expect(snap.notificationBody == "4 new messages")
    }

    @Test
    func notificationBodyUsesSingularForOne() {
        let snap = UnreadSnapshot(count: 1)
        #expect(snap.notificationBody == "1 new message")
        let named = UnreadSnapshot(count: 1, sender: "Ada")
        #expect(named.notificationBody == "Ada — 1 new")
    }

    @Test
    func notifyDeltaUsesIncreaseNotAbsoluteTotal() {
        // Badge may be 2; banner should say the +1 increase.
        let banner = UnreadSnapshot(count: max(1, 2 - 1), sender: "Ada")
        #expect(banner.notificationBody == "Ada — 1 new")
    }

    @Test
    func shouldNotifyOnlyOnIncreaseWhenUnmuted() {
        #expect(UnreadNotifyPolicy.shouldNotify(previous: 1, next: 2, isMuted: false))
        #expect(!UnreadNotifyPolicy.shouldNotify(previous: 2, next: 2, isMuted: false))
        #expect(!UnreadNotifyPolicy.shouldNotify(previous: 3, next: 2, isMuted: false))
        #expect(!UnreadNotifyPolicy.shouldNotify(previous: 1, next: 5, isMuted: true))
    }

    @Test
    func addedActivityLinesIgnoresRemovalsAndSeeds() {
        #expect(
            UnreadNotifyPolicy.addedActivityLines(
                previous: nil,
                next: "Ada=hi\nGroup=3 new messages"
            ).isEmpty
        )
        #expect(
            UnreadNotifyPolicy.addedActivityLines(
                previous: "Ada=hi\nGroup=3 new messages",
                next: "Group=3 new messages"
            ).isEmpty
        )
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "Ada=hi\nGroup=3 new messages",
            next: "Ada=2 new messages\nGroup=3 new messages"
        )
        #expect(added == ["Ada=2 new messages"])
        let parsed = UnreadNotifyPolicy.parseActivityLine(added[0])
        #expect(parsed.sender == "Ada")
        #expect(parsed.preview == "2 new messages")
    }

    @Test
    func startupSeedDoesNotTreatExistingWhatsAppUnreadAsNew() {
        // Cold launch: first activity map is a seed, not a banner.
        #expect(
            UnreadNotifyPolicy.addedActivityLines(
                previous: nil,
                next: "Ada Lovelace=Yo"
            ).isEmpty
        )
        #expect(
            !UnreadNotifyPolicy.shouldNotify(
                isMuted: false,
                unreadCount: 1,
                addedLines: []
            )
        )
    }

    @Test
    func incompleteEmptyActivityDoesNotCountAsSeedForNotify() {
        // previous nil = not seeded yet (deferred while list empty)
        #expect(
            UnreadNotifyPolicy.addedActivityLines(
                previous: nil,
                next: "Ada=Hi\nGrace=2 new messages"
            ).isEmpty
        )
        // previous "" = known zero → new lines are real
        let afterClear = UnreadNotifyPolicy.addedActivityLines(
            previous: "",
            next: "Photo=Hi"
        )
        #expect(afterClear == ["Photo=Hi"])
    }

    @Test
    func parsesEmptyActivityKeyAsPresent() {
        let snap = UnreadSnapshot.parseJSONObject([
            "count": 0,
            "activityKey": "",
        ] as [String: Any])
        #expect(snap?.activityKey == "")
        #expect(snap?.count == 0)
    }

    @Test
    func omitsActivityKeyWhenKeyAbsent() {
        let snap = UnreadSnapshot.parseJSONObject([
            "count": 1,
            "preview": "A new event has been submitted",
        ] as [String: Any])
        #expect(snap?.activityKey == nil)
        #expect(snap?.preview == "A new event has been submitted")
        #expect(snap?.notificationBody == "New activity: A new event has been submitted")
    }

    @Test
    func resolveBannerFieldsPrefersLiveThenHint() {
        let noLive = UnreadNotifyPolicy.resolveBannerFields(
            sender: nil,
            preview: nil,
            hint: (sender: "Ada", preview: "Hi")
        )
        #expect(noLive.sender == nil)
        #expect(noLive.preview == nil)

        let sameSenderFillsPreview = UnreadNotifyPolicy.resolveBannerFields(
            sender: "Ada",
            preview: nil,
            hint: (sender: "Ada", preview: "Hi")
        )
        #expect(sameSenderFillsPreview.sender == "Ada")
        #expect(sameSenderFillsPreview.preview == "Hi")

        let otherSenderIgnoresHint = UnreadNotifyPolicy.resolveBannerFields(
            sender: "Bob",
            preview: nil,
            hint: (sender: "Ada", preview: "Hi")
        )
        #expect(otherSenderIgnoresHint.sender == "Bob")
        #expect(otherSenderIgnoresHint.preview == nil)

        let liveWins = UnreadNotifyPolicy.resolveBannerFields(
            sender: "Bob",
            preview: "Yo",
            hint: (sender: "Ada", preview: "Hi")
        )
        #expect(liveWins.sender == "Bob")
        #expect(liveWins.preview == "Yo")

        let titleOnly = UnreadNotifyPolicy.resolveBannerFields(
            sender: nil,
            preview: "A new event has been submitted",
            hint: (sender: "Ada", preview: "Hi")
        )
        #expect(titleOnly.sender == nil)
        #expect(titleOnly.preview == "A new event has been submitted")
    }

    @Test
    func shouldNotifyOnlyWhenActivityLineAdded() {
        #expect(
            UnreadNotifyPolicy.shouldNotify(
                isMuted: false,
                unreadCount: 2,
                addedLines: ["Ada=hi"]
            )
        )
        #expect(
            !UnreadNotifyPolicy.shouldNotify(
                isMuted: false,
                unreadCount: 2,
                addedLines: []
            )
        )
        #expect(
            !UnreadNotifyPolicy.shouldNotify(
                isMuted: true,
                unreadCount: 2,
                addedLines: ["Ada=hi"]
            )
        )
    }

    @Test
    func parsesActivityKey() {
        let snap = UnreadSnapshot.parseJSONObject([
            "count": 2,
            "sender": "Ada",
            "preview": "hi",
            "activityKey": "Ada=hi\nGroup=3 new messages",
        ])
        #expect(snap?.activityKey?.contains("Group=3 new messages") == true)
    }
}

@Suite("RecipeUnreadProbeFallback")
@MainActor
struct RecipeUnreadProbeFallbackTests {
    @Test
    func fallbackJSEscapesRegexAndSelectors() {
        let js = RecipeUnreadProbe.fallbackJS(
            titleRegex: #"^\((\d+)\)"#,
            selectors: ["span[aria-label*='unread']"]
        )
        #expect(js.contains(#"^\((\d+)\)"#) || js.contains("\\\\("))
        #expect(js.contains("aria-label"))
        #expect(js.contains("JSON.stringify"))
    }

    @Test
    func probeUsesScriptWhenProbeFunctionDefined() async throws {
        let webView = WKWebView()
        try await Self.loadBlank(webView)
        let probe = RecipeUnreadProbe(
            catalog: RecipeCatalog.make(bundleRecipesDirectory: nil, overlayDirectory: nil),
            scriptLoader: { _ in
                "window.__jsocialProbeUnread = function(){ return {count: 7, sender: 'Ada'}; };"
            }
        )
        let account = Account(
            recipeID: RecipeID.custom,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com/")!
        )
        let snap = try #require(await probe.probeUnread(account: account, webView: webView))
        #expect(snap.count == 7)
        #expect(snap.sender == "Ada")
    }

    @Test
    func probeCallsExistingFunctionWithoutReinject() async throws {
        let webView = WKWebView()
        try await Self.loadBlank(webView)
        try await webView.evaluateJavaScript(
            "window.__jsocialProbeUnread = function(){ return {count: 11, sender: 'Bea'}; }; undefined;"
        )
        var loaderCalls = 0
        let probe = RecipeUnreadProbe(
            catalog: RecipeCatalog.make(bundleRecipesDirectory: nil, overlayDirectory: nil),
            scriptLoader: { _ in
                loaderCalls += 1
                return "window.__jsocialProbeUnread = function(){ return {count: 99}; };"
            }
        )
        let account = Account(
            recipeID: RecipeID.custom,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com/")!
        )
        let snap = try #require(await probe.probeUnread(account: account, webView: webView))
        #expect(snap.count == 11)
        #expect(snap.sender == "Bea")
        #expect(loaderCalls == 0)
    }

    @Test
    func probeFallsBackWhenProbeFunctionMissing() async throws {
        let webView = WKWebView()
        try await Self.loadBlank(webView)
        // WhatsApp ships titleRegex ^\((\d+)\) — Gmail no longer does (intentional
        // null must not fall through to a title scrape).
        try await webView.evaluateJavaScript("document.title = '(3) WhatsApp';")
        let catalog = RecipeCatalog.make(bundleRecipesDirectory: nil, overlayDirectory: nil)
        let probe = RecipeUnreadProbe(
            catalog: catalog,
            scriptLoader: { _ in "/* no probe function */" }
        )
        let account = Account(
            recipeID: RecipeID.whatsApp,
            shortLabel: "T",
            defaultURL: URL(string: "https://web.whatsapp.com/")!,
            catalog: catalog
        )
        let snap = try #require(await probe.probeUnread(account: account, webView: webView))
        #expect(snap.count == 3)
    }

    private static func loadBlank(_ webView: WKWebView) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let nav = BlankNav(cont)
            webView.navigationDelegate = nav
            objc_setAssociatedObject(webView, &BlankNav.key, nav, .OBJC_ASSOCIATION_RETAIN)
            webView.loadHTMLString("<html><head></head><body></body></html>", baseURL: nil)
        }
    }
}

@MainActor
private final class BlankNav: NSObject, WKNavigationDelegate {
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
