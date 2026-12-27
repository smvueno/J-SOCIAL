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
            groupId: "custom",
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

    @Test
    func problemsNameEachFieldThatBlocksSaving() {
        var draft = AccountDraft.new(recipeID: RecipeID.gmail)
        draft.shortLabel = "  "
        draft.defaultURLString = "mail google"
        draft.iconSource = .serviceIcon
        draft.iconSlugText = "../x"
        #expect(draft.problems == [.missingShortLabel, .invalidStartURL, .invalidIconSlug])
        #expect(!draft.isValid)

        draft.shortLabel = "Work"
        draft.defaultURLString = "https://workspace.google.com/"
        draft.iconSlugText = "Gmail"
        #expect(draft.problems == [.startURLNotAllowed])

        draft.defaultURLString = "mail.google.com"
        #expect(draft.problems.isEmpty)
        #expect(draft.isValid)
    }

    @Test
    func iconSlugIsOnlyCheckedForServiceIcons() {
        var draft = AccountDraft.new(recipeID: RecipeID.custom)
        draft.shortLabel = "Site"
        draft.defaultURLString = "https://example.com/"
        draft.iconSource = .monogram
        draft.iconSlugText = "not a slug"
        #expect(draft.problems.isEmpty)
    }

    @Test
    func customImageWithoutFileIsAProblem() {
        var draft = AccountDraft.new(recipeID: RecipeID.custom)
        draft.shortLabel = "Site"
        draft.defaultURLString = "https://example.com/"
        draft.iconSource = .customImage
        #expect(draft.problems == [.missingCustomImage])
    }

    @Test
    func everyProblemHasAHint() {
        let all: [AccountDraftProblem] = [
            .missingShortLabel, .invalidStartURL, .startURLNotAllowed, .invalidIconSlug, .missingCustomImage,
        ]
        #expect(Set(all.map(\.hint)).count == all.count)
        #expect(all.allSatisfy { !$0.hint.isEmpty })
    }
}

@Suite("AccountDraft adding")
struct AccountDraftAddingTests {
    @Test
    func blankDraftWaitsForAServiceChoice() {
        let draft = AccountDraft.blank()
        #expect(draft.needsServiceChoice)
        #expect(draft.problems == [.missingService])
        #expect(!draft.isValid)
    }

    @Test
    func choosingAServiceIsEnoughToSave() {
        var draft = AccountDraft.blank()
        draft.chooseService(RecipeID.instagram, existingLabels: [])
        #expect(!draft.needsServiceChoice)
        #expect(draft.shortLabel == "Instagram")
        #expect(draft.defaultURLString == "https://www.instagram.com/direct/inbox/")
        #expect(draft.iconSource == .profilePicture)
        #expect(draft.isValid)
    }

    @Test
    func prefilledNameIsMadeUnique() {
        var draft = AccountDraft.blank()
        draft.chooseService(RecipeID.gmail, existingLabels: ["gmail", "Gmail 2", "Work"])
        #expect(draft.shortLabel == "Gmail 3")
    }

    @Test
    func uniqueLabelKeepsAFreeName() {
        #expect(AccountDraft.uniqueLabel("WhatsApp", existingLabels: ["Instagram"]) == "WhatsApp")
        #expect(AccountDraft.uniqueLabel("WhatsApp", existingLabels: [" WhatsApp "]) == "WhatsApp 2")
    }

    @Test
    func switchingServiceReplacesAnAutomaticNameButKeepsATypedOne() {
        var draft = AccountDraft.blank()
        draft.chooseService(RecipeID.instagram, existingLabels: [])
        draft.chooseService(RecipeID.whatsApp, existingLabels: [])
        #expect(draft.shortLabel == "WhatsApp")

        draft.shortLabel = "Shop"
        draft.chooseService(RecipeID.gmail, existingLabels: [])
        #expect(draft.shortLabel == "Shop")
        #expect(draft.keepAlivePolicy == .scheduledCheck)
    }

    @Test
    func customNeedsAWebAddressBeforeSaving() {
        var draft = AccountDraft.blank()
        draft.chooseService(RecipeID.custom, existingLabels: [])
        #expect(AccountDraft.needsWebAddress(recipeID: draft.recipeID))
        #expect(draft.shortLabel == "Custom")
        #expect(draft.defaultURLString.isEmpty)
        #expect(!draft.isValid)

        draft.defaultURLString = "https://example.org/"
        #expect(draft.isValid)
        #expect(!AccountDraft.needsWebAddress(recipeID: RecipeID.gmail))
    }

    @Test
    func webAddressWithoutSchemeGetsHTTPS() {
        var draft = AccountDraft.blank()
        draft.chooseService(RecipeID.custom, existingLabels: [])
        draft.defaultURLString = "  example.org/inbox "
        #expect(draft.validatedURL() == URL(string: "https://example.org/inbox"))
        draft.defaultURLString = "http://127.0.0.1:1/"
        #expect(draft.validatedURL() == URL(string: "http://127.0.0.1:1/"))
    }

    @Test
    func schemeIsJudgedOnlyAtTheStart() {
        var draft = AccountDraft.blank()
        draft.chooseService(RecipeID.custom, existingLabels: [])
        draft.defaultURLString = "example.org/login?next=https://example.org/inbox"
        #expect(draft.validatedURL() == URL(string: "https://example.org/login?next=https://example.org/inbox"))
        #expect(draft.isValid)
        draft.defaultURLString = "ftp://example.org/"
        #expect(draft.validatedURL() == nil)
    }

    @Test
    func iconTheUserPickedSurvivesAServiceSwitch() {
        var draft = AccountDraft.blank()
        draft.chooseService(RecipeID.instagram, existingLabels: [])
        draft.iconSource = .monogram
        draft.iconKind = .monogram
        draft.chooseService(RecipeID.whatsApp, existingLabels: [])
        #expect(draft.iconSource == .monogram)

        draft.iconSource = .profilePicture
        draft.chooseService(RecipeID.custom, existingLabels: [])
        #expect(draft.iconSource == .monogram)
    }
}
