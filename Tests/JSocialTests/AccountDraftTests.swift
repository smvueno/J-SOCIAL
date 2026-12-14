import Foundation
import Testing
@testable import JSocial

@Suite("AccountDraft")
struct AccountDraftTests {
    @Test
    func rejectsInvalidURL() {
        var draft = AccountDraft.new(recipeID: RecipeID.instagram)
        draft.shortLabel = "T"
        draft.defaultURLString = "not-a-url"
        #expect(!draft.isValid)
        #expect(draft.validatedURL() == nil)
    }

    @Test
    func acceptsValidDraft() {
        var draft = AccountDraft.new(recipeID: RecipeID.whatsApp)
        draft.shortLabel = "Ops"
        draft.defaultURLString = "https://web.whatsapp.com/"
        #expect(draft.isValid)
    }

    @Test
    func sfSymbolDraftIsValidWithoutCustomFile() {
        var draft = AccountDraft.new(recipeID: RecipeID.gmail)
        draft.shortLabel = "Mail"
        draft.iconKind = .sfSymbol
        draft.iconValue = "envelope.fill"
        #expect(draft.isValid)
    }

    @Test
    func customImageRequiresFileReference() {
        var draft = AccountDraft.new()
        draft.shortLabel = "C"
        draft.iconSource = .customImage
        draft.iconKind = .customImage
        #expect(!draft.isValid)
        draft.iconValue = "custom"
        #expect(!draft.isValid)
    }

    @Test
    func applyRecipeDefaultsSeedsURLAndLinkPolicy() {
        var draft = AccountDraft.new(recipeID: RecipeID.instagram)
        draft.recipeID = RecipeID.whatsApp
        draft.applyRecipeDefaults()
        #expect(draft.defaultURLString == "https://web.whatsapp.com/")
        #expect(draft.openExternalLinks == true)
        #expect(draft.keepAlivePolicy == .smartWarm)
        #expect(draft.checkIntervalSeconds == 300)
    }

    @Test
    func gmailDefaultsPreferScheduledCheck() {
        let draft = AccountDraft.new(recipeID: RecipeID.gmail)
        #expect(draft.keepAlivePolicy == .scheduledCheck)
        #expect(draft.checkIntervalSeconds == 600)
        #expect(draft.iconSource == .profilePicture)
    }

    @Test
    func profileCapableRecipesDefaultToProfileIcon() {
        #expect(AccountDraft.new(recipeID: RecipeID.instagram).iconSource == .profilePicture)
        #expect(AccountDraft.new(recipeID: RecipeID.whatsApp).iconSource == .profilePicture)
        #expect(AccountDraft.new(recipeID: RecipeID.custom).iconSource == .monogram)
    }

    @Test
    func seedsKeepAliveFromPreferencesWhenRecipeOmits() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let dir = root.appendingPathComponent("recipes/prefsSeed", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let recipe = Recipe(
            id: "prefsSeed",
            displayName: "Prefs Seed",
            groupId: AccountGroup.customID,
            startURL: URL(string: "https://example.com/")!,
            userAgent: .chrome,
            iconSymbol: "globe",
            monogram: "PS",
            defaults: RecipeLifecycleDefaults()
        )
        try JSONEncoder().encode(recipe).write(to: dir.appendingPathComponent("recipe.json"))
        let catalog = RecipeCatalog.make(
            bundleRecipesDirectory: nil,
            overlayDirectory: root.appendingPathComponent("recipes")
        )
        var prefs = AppPreferences.default
        prefs.defaultKeepAlivePolicy = .scheduledCheck
        prefs.defaultCheckIntervalSeconds = 3_600
        prefs.defaultIdleCoolSeconds = 300

        let draft = AccountDraft.new(recipeID: "prefsSeed", catalog: catalog, preferences: prefs)
        #expect(draft.keepAlivePolicy == .scheduledCheck)
        #expect(draft.checkIntervalSeconds == 3_600)
        #expect(draft.idleCoolSeconds == 300)

        var switched = draft
        switched.recipeID = "prefsSeed"
        switched.applyRecipeDefaults(catalog: catalog, preferences: prefs)
        #expect(switched.keepAlivePolicy == .scheduledCheck)
        #expect(switched.checkIntervalSeconds == 3_600)
        #expect(switched.idleCoolSeconds == 300)
    }

    @Test
    func recipeKeepAliveDefaultsStillWinOverPreferences() {
        var prefs = AppPreferences.default
        prefs.defaultKeepAlivePolicy = .alwaysWarm
        prefs.defaultCheckIntervalSeconds = 3_600
        prefs.defaultIdleCoolSeconds = 30
        let draft = AccountDraft.new(recipeID: RecipeID.gmail, preferences: prefs)
        #expect(draft.keepAlivePolicy == .scheduledCheck)
        #expect(draft.checkIntervalSeconds == 600)
    }
}
