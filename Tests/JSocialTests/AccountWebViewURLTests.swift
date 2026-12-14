import Foundation
import Testing
@testable import JSocial

@Suite("AccountWebViewManager")
@MainActor
struct AccountWebViewURLTests {
    @Test
    func prefersPersistableLastURL() {
        let defaultURL = URL(string: "https://www.instagram.com/direct/inbox/")!
        let lastURL = URL(string: "https://www.instagram.com/direct/t/123/")!
        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "Client A",
            defaultURL: defaultURL,
            lastURL: lastURL
        )
        #expect(AccountWebViewManager.preferredURL(for: account) == lastURL)
    }

    @Test
    func rejectsNonHTTPLastURL() {
        let defaultURL = URL(string: "https://web.whatsapp.com/")!
        let account = Account(
            recipeID: RecipeID.whatsApp,
            shortLabel: "Bookings",
            defaultURL: defaultURL,
            lastURL: URL(string: "about:blank")
        )
        #expect(AccountWebViewManager.preferredURL(for: account) == defaultURL)
        #expect(AccountWebViewManager.isPersistable(URL(string: "https://example.com")!) == true)
        #expect(AccountWebViewManager.isPersistable(URL(string: "file:///tmp")!) == false)
    }

    @Test
    func rejectsGmailMarketingLastURL() {
        let defaultURL = URL(string: "https://mail.google.com/mail/")!
        let marketing = URL(string: "https://workspace.google.com/intl/en-US/gmail/")!
        let account = Account(
            recipeID: RecipeID.gmail,
            shortLabel: "GM",
            defaultURL: defaultURL,
            lastURL: marketing
        )
        #expect(AccountWebViewManager.isPersistable(marketing, recipeID: RecipeID.gmail) == false)
        #expect(AccountWebViewManager.preferredURL(for: account) == defaultURL)
    }

    @Test
    func resetToStartPageClearsLastURL() async throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)

        let defaultURL = URL(string: "https://mail.google.com/mail/")!
        let stuckURL = URL(string: "https://mail.google.com/mail/u/0/#settings/labels")!
        var account = Account(
            recipeID: RecipeID.gmail,
            shortLabel: "Gmail",
            defaultURL: defaultURL,
            lastURL: stuckURL
        )
        try store.replaceAll([account])
        account = store.accounts[0]

        let manager = AccountWebViewManager(accountStore: store)
        manager.select(accountID: account.id)

        let deadline = ContinuousClock.now + .seconds(8)
        while ContinuousClock.now < deadline {
            if case .loaded = manager.loadState { break }
            try await Task.sleep(for: .milliseconds(50))
        }

        manager.resetToStartPage(for: account.id)
        let updated = store.account(id: account.id)
        #expect(updated?.lastURL == nil)
        #expect(AccountWebViewManager.preferredURL(for: updated!) == defaultURL)
        #expect(manager.activeAccountID == account.id)
        #expect(manager.lifecycleState(for: account.id) == .active)
        #expect(manager.webViewGeneration >= 1)
    }

    @Test
    func unreadCheckDefaultsToStartURLEvenWithLastURL() {
        let inbox = URL(string: "https://web.whatsapp.com/")!
        let chat = URL(string: "https://web.whatsapp.com/#chat")!
        let account = Account(
            recipeID: RecipeID.whatsApp,
            shortLabel: "WA",
            defaultURL: inbox,
            lastURL: chat
        )
        let catalog = RecipeCatalog.make(bundleRecipesDirectory: nil, overlayDirectory: nil)
        #expect(AccountWebViewManager.preferredURL(for: account) == chat)
        #expect(AccountWebViewManager.unreadCheckURL(for: account, catalog: catalog) == inbox)
    }

    @Test
    func unreadCheckCanOptIntoLastURL() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("jsocial-unread-check-\(UUID().uuidString)", isDirectory: true)
        let dir = root.appendingPathComponent("recipes/odd", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        var recipe = Recipe(
            id: "odd",
            displayName: "Odd",
            groupId: AccountGroup.customID,
            startURL: URL(string: "https://example.com/inbox")!,
            userAgent: .chrome,
            iconSymbol: "globe",
            monogram: "OD",
            unreadCheckUsesStartURL: false
        )
        try JSONEncoder().encode(recipe).write(to: dir.appendingPathComponent("recipe.json"))
        let catalog = RecipeCatalog.make(
            bundleRecipesDirectory: nil,
            overlayDirectory: root.appendingPathComponent("recipes")
        )

        let start = URL(string: "https://example.com/inbox")!
        let last = URL(string: "https://example.com/thread/1")!
        let account = Account(
            recipeID: "odd",
            shortLabel: "O",
            defaultURL: start,
            lastURL: last,
            catalog: catalog
        )
        #expect(AccountWebViewManager.unreadCheckURL(for: account, catalog: catalog) == last)
    }

    @Test
    func unreadCheckUsesStartURLDefaultsTrueWhenOmittedFromJSON() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/"}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.unreadCheckUsesStartURL == true)
    }
}
