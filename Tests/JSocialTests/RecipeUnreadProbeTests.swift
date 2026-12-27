import Foundation
import Testing
import WebKit
@testable import JSocial

@Suite("RecipeUnreadProbe")
@MainActor
struct RecipeUnreadProbeTests {
    private static let titleRegex = #"^\((\d+)\)"#
    private static let whatsAppSelectors = [
        "span[aria-label*='unread message']",
        "[data-testid='icon-unread-count']",
    ]

    private func fallback(
        in webView: WKWebView,
        title: String,
        titleRegex: String? = RecipeUnreadProbeTests.titleRegex,
        selectors: [String] = []
    ) async throws -> UnreadSnapshot {
        _ = try await webView.evaluateJavaScript("document.title = \(JSLiteral.string(title)); 0;")
        let raw = try await webView.evaluateJavaScript(
            RecipeUnreadProbe.fallbackJS(titleRegex: titleRegex, selectors: selectors)
        )
        return try #require(UnreadSnapshot.parseJSONString(raw))
    }

    private func account(_ recipeID: String, catalog: RecipeCatalog) -> Account {
        Account(
            recipeID: recipeID,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com/")!,
            catalog: catalog
        )
    }

    @Test
    func fallbackZeroIsTrustedWhenTitleWasRead() async throws {
        let webView = WKWebView()
        try await TestWebPage.loadBlank(webView)
        let snap = try await fallback(in: webView, title: "Inbox")
        #expect(snap.count == 0)
        #expect(snap.activityKey == "")
    }

    @Test
    func fallbackCountOmitsActivityKey() async throws {
        let webView = WKWebView()
        try await TestWebPage.loadBlank(webView)
        let snap = try await fallback(in: webView, title: "(3) Inbox")
        #expect(snap.count == 3)
        #expect(snap.activityKey == nil)
    }

    @Test
    func fallbackZeroWithoutTitleOrConfigIsUntrusted() async throws {
        let webView = WKWebView()
        try await TestWebPage.loadBlank(webView)
        #expect(try await fallback(in: webView, title: "").activityKey == nil)
        #expect(try await fallback(in: webView, title: "Inbox", titleRegex: nil).activityKey == nil)
    }

    @Test
    func fallbackCountsOneBadgeOnceAcrossSelectorsAndTitle() async throws {
        let webView = WKWebView()
        try await TestWebPage.load(
            """
            <html><head></head><body>
            <span aria-label="2 unread messages" data-testid="icon-unread-count">2</span>
            </body></html>
            """,
            in: webView
        )
        let withTitle = try await fallback(
            in: webView,
            title: "(2) WhatsApp",
            selectors: Self.whatsAppSelectors
        )
        #expect(withTitle.count == 2)
        let selectorsOnly = try await fallback(
            in: webView,
            title: "WhatsApp",
            selectors: Self.whatsAppSelectors
        )
        #expect(selectorsOnly.count == 2)
    }

    @Test
    func fallbackSequenceClearsBadgeAndLaterBanners() async throws {
        let webView = WKWebView()
        try await TestWebPage.loadBlank(webView)
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)
        unread.weakCountAwaitNanoseconds = 0

        unread.applyProbe(try await fallback(in: webView, title: "(3) Inbox"), for: account.id)
        #expect(unread.count(for: account.id) == 3)
        await unread.flushPendingWeakNotifiesForTesting()

        unread.applyProbe(try await fallback(in: webView, title: "Inbox"), for: account.id)
        #expect(unread.count(for: account.id) == 0)

        let before = unread.bannersEnqueued
        unread.applyProbe(try await fallback(in: webView, title: "(2) Inbox"), for: account.id)
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.count(for: account.id) == 2)
        #expect(unread.bannersEnqueued == before + 1)
    }

    private func probeReturningNull(
        title: String,
        body: String = "",
        catalog: RecipeCatalog,
        recipeID: String
    ) async throws -> (UnreadSnapshot?, loaderCalls: Int) {
        let webView = WKWebView()
        try await TestWebPage.load("<html><head></head><body>\(body)</body></html>", in: webView)
        _ = try await webView.evaluateJavaScript(
            "document.title = \(JSLiteral.string(title)); window.__jsocialProbeUnread = function(){ return null; }; 0;"
        )
        var loaderCalls = 0
        let probe = RecipeUnreadProbe(catalog: catalog, scriptLoader: { _ in
            loaderCalls += 1
            return "window.__jsocialProbeUnread = function(){ return {count: 99}; };"
        })
        let snap = await probe.probeUnread(account: account(recipeID, catalog: catalog), webView: webView)
        return (snap, loaderCalls)
    }

    @Test
    func probeNotReadyReportsTitleCountOnly() async throws {
        let catalog = try TestSupport.catalogWithSimpleUnreadRecipe()
        let (snap, loaderCalls) = try await probeReturningNull(
            title: "(3) WhatsApp", catalog: catalog, recipeID: "simple"
        )
        #expect(snap == UnreadSnapshot(count: 3))
        #expect(snap?.activityKey == nil)
        #expect(loaderCalls == 0)
    }

    @Test
    func probeNotReadyWithoutTitleCountKeepsBadge() async throws {
        let catalog = try TestSupport.catalogWithSimpleUnreadRecipe()
        let (snap, _) = try await probeReturningNull(
            title: "WhatsApp",
            body: #"<span aria-label="2 unread messages" data-testid="icon-unread-count">2</span>"#,
            catalog: catalog,
            recipeID: "simple"
        )
        #expect(snap == nil)
    }

    @Test
    func probeNotReadyWithoutTitleRegexKeepsBadge() async throws {
        let catalog = RecipeCatalog.make(bundleRecipesDirectory: nil, overlayDirectory: nil)
        let (snap, loaderCalls) = try await probeReturningNull(
            title: "(3) WhatsApp", catalog: catalog, recipeID: RecipeID.whatsApp
        )
        #expect(snap == nil)
        #expect(loaderCalls == 0)
    }

    @Test
    func bundledRecipesDeclareTitleCountOnlyWhereWanted() throws {
        for id in [RecipeID.whatsApp, RecipeID.instagram] {
            let recipe = try TestSupport.bundledRecipe(id)
            #expect(recipe.unread == UnreadRecipe(titleRegex: Self.titleRegex))
        }
        #expect(try TestSupport.bundledRecipe(RecipeID.gmail).unread.titleRegex == nil)
    }

    @Test
    func injectedProbeReturningNullUsesTitleCountOnly() async throws {
        let catalog = try TestSupport.catalogWithSimpleUnreadRecipe()
        for (title, expected) in [("(3) WhatsApp", UnreadSnapshot(count: 3)), ("WhatsApp", nil)] {
            let webView = WKWebView()
            try await TestWebPage.loadBlank(webView)
            _ = try await webView.evaluateJavaScript("document.title = \(JSLiteral.string(title)); 0;")
            let probe = RecipeUnreadProbe(catalog: catalog, scriptLoader: { _ in
                "window.__jsocialProbeUnread = function(){ return null; };"
            })
            let snap = await probe.probeUnread(account: account("simple", catalog: catalog), webView: webView)
            #expect(snap == expected)
        }
    }

    @Test
    func pageWithoutProbeUsesFallbackWithoutDoubleCount() async throws {
        let webView = WKWebView()
        try await TestWebPage.load(
            """
            <html><head><title>(2) WhatsApp</title></head><body>
            <span aria-label="2 unread messages" data-testid="icon-unread-count">2</span>
            </body></html>
            """,
            in: webView
        )
        let catalog = try TestSupport.catalogWithSimpleUnreadRecipe()
        let probe = RecipeUnreadProbe(catalog: catalog, scriptLoader: { _ in "/* no probe function */" })
        let snap = try #require(
            await probe.probeUnread(account: account("simple", catalog: catalog), webView: webView)
        )
        #expect(snap.count == 2)
    }
}
