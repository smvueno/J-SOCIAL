import Foundation
import Testing
@testable import JSocial

@Suite("RecipeCatalog")
struct RecipeCatalogTests {
    @Test
    func bundledRecipesDecode() throws {
        let gmail = try TestSupport.bundledRecipe(RecipeID.gmail)
        #expect(gmail.userAgent == .safari)
        #expect(gmail.rejectHostSuffixes.contains("workspace.google.com"))
        #expect(gmail.allowedHostSuffixes.contains("accounts.google.com"))
        #expect(gmail.allowedHostSuffixes.contains("myaccount.google.com"))
        #expect(gmail.hideWebAuthn == true)
        #expect(gmail.iconSlug == "gmail")
        #expect(gmail.profilePicture == true)

        let wa = try TestSupport.bundledRecipe(RecipeID.whatsApp)
        #expect(wa.userAgent == .chrome)
        #expect(wa.preferredContentMode == .desktop)
        #expect(wa.prepareMediaCapture == true)
    }

    @Test
    func olderRecipeFileWithSchemaVersionStillLoads() throws {
        let json = #"""
        {
          "schemaVersion": 1,
          "id": "old",
          "displayName": "Old",
          "groupId": "messages",
          "startURL": "https://example.com/",
          "unread": { "titleRegex": "^\\((\\d+)\\)", "selectors": [] }
        }
        """#
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.id == "old")
        #expect(recipe.unread.titleRegex == #"^\((\d+)\)"#)
        #expect(recipe.allowsMediaCaptureWithoutAsking == false)
    }

    @Test
    func mediaCaptureOptInDecodes() throws {
        let json = #"""
        {
          "id": "calls",
          "displayName": "Calls",
          "startURL": "https://calls.example.com/",
          "allowsMediaCaptureWithoutAsking": true
        }
        """#
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.allowsMediaCaptureWithoutAsking)
        #expect(recipe.prepareMediaCapture == false)
    }

    @Test
    func overlayWinsOverBase() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("jsocial-recipe-\(UUID().uuidString)", isDirectory: true)
        let overlay = root.appendingPathComponent("recipes", isDirectory: true)
        let gmailDir = overlay.appendingPathComponent("gmail", isDirectory: true)
        try FileManager.default.createDirectory(at: gmailDir, withIntermediateDirectories: true)

        var overridden = try TestSupport.bundledRecipe(RecipeID.gmail)
        overridden.displayName = "Gmail Overlay"
        overridden.userAgent = .chrome
        let data = try JSONEncoder().encode(overridden)
        try data.write(to: gmailDir.appendingPathComponent("recipe.json"))

        let catalog = RecipeCatalog.make(
            bundleRecipesDirectory: TestSupport.sourceRecipesDirectory(),
            overlayDirectory: overlay
        )
        let recipe = catalog.recipe(id: RecipeID.gmail)
        #expect(recipe.displayName == "Gmail Overlay")
        #expect(recipe.userAgent == .chrome)
        #expect(catalog.recipe(id: RecipeID.whatsApp).displayName == "WhatsApp")

        try? FileManager.default.removeItem(at: root)
    }

    @Test
    func unknownIDFallsBackToCustom() {
        let catalog = RecipeCatalog.make(bundleRecipesDirectory: nil, overlayDirectory: nil)
        let recipe = catalog.recipe(id: "no-such-service")
        #expect(recipe.id == RecipeID.custom)
    }

    @Test
    func newOverlayRecipeAppearsInCatalog() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("jsocial-recipe-\(UUID().uuidString)", isDirectory: true)
        let overlay = root.appendingPathComponent("recipes", isDirectory: true)
        let slackDir = overlay.appendingPathComponent("slack", isDirectory: true)
        try FileManager.default.createDirectory(at: slackDir, withIntermediateDirectories: true)

        let slack = Recipe(
            id: "slack",
            displayName: "Slack",
            groupId: "messages",
            startURL: URL(string: "https://app.slack.com/")!,
            userAgent: .chrome,
            iconSymbol: "number",
            monogram: "SL"
        )
        try JSONEncoder().encode(slack).write(to: slackDir.appendingPathComponent("recipe.json"))

        let catalog = RecipeCatalog.make(bundleRecipesDirectory: nil, overlayDirectory: overlay)
        #expect(catalog.recipe(id: "slack").displayName == "Slack")
        #expect(catalog.allRecipes.contains { $0.id == "slack" })

        try? FileManager.default.removeItem(at: root)
    }

    @Test
    func rejectsHostFromRecipe() {
        let catalog = TestSupport.bundledCatalog()
        #expect(catalog.rejectsHost("workspace.google.com", forRecipeID: RecipeID.gmail))
        #expect(catalog.rejectsHost("foo.workspace.google.com", forRecipeID: RecipeID.gmail))
        #expect(!catalog.rejectsHost("mail.google.com", forRecipeID: RecipeID.gmail))
        #expect(!catalog.rejectsHost("workspace.google.com", forRecipeID: RecipeID.whatsApp))
    }

    @Test
    func missingResourceBundleLeavesCustom() {
        let empty = FileManager.default.temporaryDirectory
            .appendingPathComponent("jsocial-empty-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        let catalog = RecipeCatalog.make(bundleRecipesDirectory: empty, overlayDirectory: nil)
        #expect(catalog.allRecipes == [Recipe.fallbackCustom])
        #expect(catalog.recipe(id: RecipeID.gmail).id == RecipeID.custom)
        try? FileManager.default.removeItem(at: empty)
    }

    @Test
    func reloadPicksUpOverlayWithoutNewCatalog() throws {
        let root = try TestSupport.temporaryDirectory(named: "live-reload-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: root)
            RecipeCatalog.shared.reload()
        }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)
        let overlay = try AppPaths.recipesDirectoryURL(fileManager: fm)
        let dir = overlay.appendingPathComponent("liveReloadTest", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let recipe = Recipe(
            id: "liveReloadTest",
            displayName: "Live Reload",
            groupId: "custom",
            startURL: URL(string: "https://example.com/live")!,
            userAgent: .chrome,
            iconSymbol: "arrow.clockwise",
            monogram: "LR"
        )
        try JSONEncoder().encode(recipe).write(to: dir.appendingPathComponent("recipe.json"))

        RecipeCatalog.shared.reload(fileManager: fm)
        #expect(RecipeCatalog.shared.recipe(id: "liveReloadTest").displayName == "Live Reload")
        #expect(RecipeCatalog.shared.allRecipes.contains { $0.id == "liveReloadTest" })
    }

    @Test
    func customRecipeFileMatchesFallbackCustom() throws {
        #expect(try TestSupport.bundledRecipe(RecipeID.custom) == Recipe.fallbackCustom)
    }

    /// Only Custom has a Swift copy: a bundled recipe that fails to load is missing from the app.
    @Test
    func everyBundledRecipeLoadsWithoutIssues() {
        let catalog = TestSupport.bundledCatalog()
        #expect(catalog.loadIssues.isEmpty)
        #expect(Set(catalog.allRecipes.map(\.id)) == [
            RecipeID.instagram, RecipeID.whatsApp, RecipeID.gmail, RecipeID.custom,
        ])
    }

    @Test
    func unreadScriptCompositionIncludesSharedAndProbeHooks() throws {
        for id in [
            RecipeID.instagram,
            RecipeID.whatsApp,
            RecipeID.gmail,
        ] {
            let source = try #require(RecipeCatalog.shared.unreadScriptSource(forRecipeID: id))
            #expect(source.contains("__jsocialStartUnreadWatch"), "shared watch missing for \(id)")
            #expect(source.contains("__jsocialProbeUnread"), "probe hook missing for \(id)")
        }
    }

    @Test
    func profilePictureScriptCompositionIncludesSharedAndFetchHooks() throws {
        for id in [RecipeID.instagram, RecipeID.whatsApp, RecipeID.gmail] {
            let source = try #require(RecipeCatalog.shared.profilePictureScriptSource(forRecipeID: id))
            #expect(source.contains("__jsocialStartProfileWatch"), "shared watch missing for \(id)")
            #expect(source.contains("__jsocialFetchProfilePicture"), "fetch hook missing for \(id)")
            #expect(source.contains("__jsocialProfileReady"), "ready hook missing for \(id)")
        }
        #expect(RecipeCatalog.shared.profilePictureScriptSource(forRecipeID: RecipeID.custom) == nil)
    }

    @Test
    func profilePictureUpgradePolicyIsRecipeOwned() throws {
        // Shared watch must not special-case WA CDN hosts — upgrade/skip is recipe hook only.
        let gmail = try #require(RecipeCatalog.shared.profilePictureScriptSource(forRecipeID: RecipeID.gmail))
        #expect(!gmail.contains("cdn.whatsapp.net"))
        #expect(!gmail.contains("mmg.whatsapp.net"))
        #expect(!gmail.contains("stp=dst-jpg_s"))

        let wa = try #require(RecipeCatalog.shared.profilePictureScriptSource(forRecipeID: RecipeID.whatsApp))
        // WA recipe identity-overrides after shared default (CDN size bumps 403).
        #expect(wa.contains("Size bumps on WA CDN"))
        let lastOverride = wa.range(of: "window.__jsocialUpgradeAvatarURL = function", options: .backwards)
        #expect(lastOverride != nil)
    }

    @Test
    func instagramShipsOptimizeScript() {
        // Characterization: IG ships optimize today. Other recipes may add optimize.js —
        // do not assert absence on Gmail (mechanism is generic).
        let ig = RecipeCatalog.shared.optimizeScriptSource(forRecipeID: RecipeID.instagram)
        #expect(ig != nil)
        #expect(ig?.contains("__jsocialIGOptimize") == true)
    }

    @Test
    func whatsAppOptimizeKillsMainIntroZoom() throws {
        let wa = try #require(RecipeCatalog.shared.optimizeScriptSource(forRecipeID: RecipeID.whatsApp))
        #expect(wa.contains("__jsocialWAOptimize"))
        #expect(wa.contains("jsocial-wa-no-intro"))
        #expect(wa.contains("[data-testid=\"wa-web-main-screen\"] > .two"))
        #expect(wa.contains(".app-wrapper-web .two"))
        #expect(wa.contains("animation:none!important"))
        // Do not pin hashed Meta class / keyframe names — they churn.
        #expect(!wa.contains("xcgwb2z"))
        #expect(!wa.contains("xrbhvgu"))
    }

    @Test
    func instagramOptimizeAvoidsRafWrapAndGatesLiteOffPlayback() throws {
        let ig = try #require(RecipeCatalog.shared.optimizeScriptSource(forRecipeID: RecipeID.instagram))
        // Reliability: do not permanently wrap requestAnimationFrame (broke Reels after a while).
        #expect(!ig.contains("requestAnimationFrame ="))
        #expect(!ig.contains("installRafCap"))
        // Direct CSS idle only when not on playback / visible video.
        #expect(ig.contains("jsocial-ig-direct"))
        #expect(ig.contains("onPlaybackSurface"))
        #expect(ig.contains("hasVisibleVideo"))
        #expect(ig.contains("jsocial-frozen"))
    }

    @Test
    func overlayUnreadScriptWinsOverBundle() throws {
        let root = try TestSupport.temporaryDirectory(named: "overlay-unread-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)
        let overlay = try AppPaths.recipesDirectoryURL(fileManager: fm)
        let dir = overlay.appendingPathComponent(RecipeID.gmail, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let marker = "window.__jsocialProbeUnread = function(){ return {count: 42}; }; /* overlay-marker-\(UUID().uuidString) */"
        try marker.write(
            to: dir.appendingPathComponent("unread.js"),
            atomically: true,
            encoding: .utf8
        )

        let source = try #require(
            RecipeCatalog.shared.unreadScriptSource(forRecipeID: RecipeID.gmail, fileManager: fm)
        )
        #expect(source.contains("overlay-marker-"))
        #expect(source.contains("__jsocialStartUnreadWatch"))
    }

    @Test
    func gmailUnreadTrustsEmptyInboxActivityKey() throws {
        // Read source file — not RecipeCatalog.shared (parallel overlay tests mutate App Support).
        let url = TestSupport.sourceRecipesDirectory()
            .appendingPathComponent("gmail/unread.js", isDirectory: false)
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains("inboxNavCount"))
        #expect(source.contains("受信トレイ"))
        #expect(source.contains("activityKey = ''"))
    }

    @Test
    func gmailUnreadPublishesPrimaryInboxListOnly() throws {
        let url = TestSupport.sourceRecipesDirectory()
            .appendingPathComponent("gmail/unread.js", isDirectory: false)
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains("isNonPrimaryHash"))
        #expect(source.contains("titleLooksNonPrimary"))
        #expect(source.contains("listLooksStaleForInboxBadge"))
        #expect(source.contains("#category/updates") || source.contains("#category/"))
        // Wrong surface → null (keep Primary baseline), Meta Suite pattern.
        #expect(source.contains("if (!onInboxList()) return null"))
        #expect(source.contains("if (listLooksStaleForInboxBadge(count)) return null"))
        // No titleRegex fallback — intentional null must keep Primary baseline (Meta pattern).
        let recipe = try TestSupport.bundledRecipe(RecipeID.gmail)
        #expect(recipe.unread.titleRegex == nil)
    }

    @Test
    func instagramUnreadTrustsClearOffListWithVisibleRows() throws {
        let url = TestSupport.sourceRecipesDirectory()
            .appendingPathComponent("instagram/unread.js", isDirectory: false)
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains("listRows.length > 0"))
        #expect(source.contains("offList.activityKey = ''"))
    }

    @Test
    func whatsAppUnreadScrubsIconLigatures() throws {
        let url = TestSupport.sourceRecipesDirectory()
            .appendingPathComponent("whatsApp/unread.js", isDirectory: false)
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains("scrubPreview"))
        #expect(source.contains("textSkippingIcons"))
        #expect(source.contains("(?:wd[sc]-)?ic-"))
        #expect(source.contains("recalled"))
    }
}

@Suite("AppPreferences")
struct AppPreferencesTests {
    /// Settings no longer shows startup concurrency or the default times; saved values must still load.
    @Test
    func valuesNoLongerShownInSettingsStillLoad() throws {
        let json = #"{"schemaVersion":1,"maxWarmWebViews":4,"chromeVersion":"136.0.0.0","startupWarmConcurrency":3,"defaultCheckIntervalSeconds":3600,"defaultIdleCoolSeconds":900}"#
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(decoded.startupWarmConcurrency == 3)
        #expect(decoded.defaultCheckIntervalSeconds == 3_600)
        #expect(decoded.defaultIdleCoolSeconds == 900)
    }

    @Test
    func oldSchemaVersionKeyLoadsAndIsNotWrittenBack() throws {
        let json = #"{"schemaVersion":1,"maxWarmWebViews":3}"#
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(decoded.maxWarmWebViews == 3)
        let encoded = String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self)
        #expect(!encoded.contains("schemaVersion"))
    }

    /// The default times were removed from Settings because every bundled service sets its own.
    @Test
    func everyBundledServiceChoosesItsOwnKeepAliveTimes() {
        let catalog = RecipeCatalog.make(
            bundleRecipesDirectory: TestSupport.sourceRecipesDirectory(),
            overlayDirectory: nil
        )
        #expect(!catalog.allRecipes.isEmpty)
        for recipe in catalog.allRecipes {
            #expect(recipe.defaults.keepAlive != nil, "\(recipe.id)")
            #expect(recipe.defaults.checkIntervalSeconds != nil, "\(recipe.id)")
            #expect(recipe.defaults.idleCoolSeconds != nil, "\(recipe.id)")
        }
    }

    @Test
    func defaultsAndDecode() throws {
        let json = #"{"schemaVersion":1,"maxWarmWebViews":2,"chromeVersion":"140.0.0.0"}"#
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(decoded.maxWarmWebViews == 2)
        #expect(decoded.chromeVersion == "140.0.0.0")
        #expect(decoded.systemURLSchemes == AppPreferences.default.systemURLSchemes)
        #expect(decoded.defaultKeepAlivePolicy == .smartWarm)
        #expect(decoded.defaultCheckIntervalSeconds == AccountKeepAliveLimits.defaultIntervalSeconds)
        #expect(decoded.defaultIdleCoolSeconds == AccountKeepAliveLimits.defaultIdleCoolSeconds)
        #expect(decoded.appearance == .automatic)
        #expect(decoded.showDockTitles == true)
        #expect(decoded.showTitleBarStats == true)
    }

    @Test
    func missingAppearanceDefaultsToAutomatic() throws {
        let json = #"{"schemaVersion":1,"maxWarmWebViews":4,"chromeVersion":"136.0.0.0"}"#
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(decoded.appearance == .automatic)
    }

    @Test
    func missingShowDockTitlesDefaultsToTrue() throws {
        let json = #"{"schemaVersion":1,"maxWarmWebViews":4,"chromeVersion":"136.0.0.0"}"#
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(decoded.showDockTitles == true)
    }

    @Test
    func missingShowTitleBarStatsDefaultsToTrue() throws {
        let json = #"{"schemaVersion":1,"maxWarmWebViews":4,"chromeVersion":"136.0.0.0"}"#
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(decoded.showTitleBarStats == true)
    }

    @Test
    func roundTripsAppearance() throws {
        var prefs = AppPreferences.default
        prefs.appearance = .dark
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: data)
        #expect(decoded.appearance == .dark)
        #expect(decoded.appearance.preferredColorScheme == .dark)
        #expect(AppearancePreference.automatic.preferredColorScheme == nil)
        #expect(AppearancePreference.light.preferredColorScheme == .light)
    }

    @Test
    func roundTripsShowDockTitles() throws {
        var prefs = AppPreferences.default
        prefs.showDockTitles = false
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: data)
        #expect(decoded.showDockTitles == false)
    }

    @Test
    func roundTripsShowTitleBarStats() throws {
        var prefs = AppPreferences.default
        prefs.showTitleBarStats = false
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: data)
        #expect(decoded.showTitleBarStats == false)
        #expect(AppPreferences.default.showTitleBarStats == true)
    }

    @Test
    func roundTripsDefaultKeepAlive() throws {
        var prefs = AppPreferences.default
        prefs.defaultKeepAlivePolicy = .scheduledCheck
        prefs.defaultCheckIntervalSeconds = 3_600
        prefs.defaultIdleCoolSeconds = 300
        prefs.maxWarmWebViews = 2
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: data)
        #expect(decoded.defaultKeepAlivePolicy == .scheduledCheck)
        #expect(decoded.defaultCheckIntervalSeconds == 3_600)
        #expect(decoded.defaultIdleCoolSeconds == 300)
        #expect(decoded.maxWarmWebViews == 2)
    }

    @Test
    func clampsDefaultKeepAliveIntervals() {
        let prefs = AppPreferences(
            defaultCheckIntervalSeconds: 1,
            defaultIdleCoolSeconds: 86_400
        )
        #expect(prefs.defaultCheckIntervalSeconds == AccountKeepAliveLimits.minIntervalSeconds)
        #expect(prefs.defaultIdleCoolSeconds == AccountKeepAliveLimits.maxIdleCoolSeconds)
    }

    @Test
    func migratesLegacyColdDefaultKeepAlive() throws {
        let json = #"{"schemaVersion":1,"maxWarmWebViews":4,"chromeVersion":"136.0.0.0","defaultKeepAlivePolicy":"coldOnLeave"}"#
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))
        #expect(decoded.defaultKeepAlivePolicy == .scheduledCheck)
    }

    @Test
    func clampsWarmSlots() {
        let prefs = AppPreferences(maxWarmWebViews: 0)
        #expect(prefs.maxWarmWebViews == 1)
    }

    @Test
    func preferencesStoreRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("jsocial-prefs-\(UUID().uuidString).json")
        let store = PreferencesStore(fileURL: url, createIfMissing: false)
        var prefs = AppPreferences.default
        prefs.chromeVersion = "141.0.0.0"
        prefs.defaultKeepAlivePolicy = .alwaysWarm
        prefs.showDockTitles = false
        prefs.defaultCheckIntervalSeconds = 900
        try store.save(prefs)
        let reloaded = PreferencesStore(fileURL: url)
        #expect(reloaded.current.chromeVersion == "141.0.0.0")
        #expect(reloaded.current.defaultKeepAlivePolicy == .alwaysWarm)
        #expect(reloaded.current.showDockTitles == false)
        #expect(reloaded.current.defaultCheckIntervalSeconds == 900)
        try? FileManager.default.removeItem(at: url)
    }
}
