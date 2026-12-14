import Foundation
import Testing
@testable import JSocial

@Suite("LeaveOpenConversationPolicy")
struct LeaveOpenConversationPolicyTests {
    private let inbox = URL(string: "https://www.instagram.com/direct/inbox/")!
    private let thread = URL(string: "https://www.instagram.com/direct/t/123/")!
    private let other = URL(string: "https://www.instagram.com/direct/requests/")!
    private let igConfig = LeaveOpenConversationConfig(
        mode: .navigateToList,
        pathContainsAny: ["/direct/t/"],
        navigateStyle: .soft
    )
    private let waConfig = LeaveOpenConversationConfig(mode: .visibility)

    @Test
    func missingConfigMeansOff() {
        #expect(LeaveOpenConversationPolicy.resolvedMode(nil) == LeaveOpenConversationMode.none)
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: thread,
                config: nil,
                accountDefault: inbox
            ) == nil
        )
        #expect(
            LeaveOpenConversationPolicy.shouldRestore(
                lastURL: thread,
                currentURL: inbox,
                config: nil
            ) == false
        )
    }

    @Test
    func emptyPathListMeansOffForNavigate() {
        let empty = LeaveOpenConversationConfig(mode: .navigateToList, pathContainsAny: [])
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: thread,
                config: empty,
                accountDefault: inbox
            ) == nil
        )
    }

    @Test
    func visibilityModeDoesNotNavigateOrRestore() {
        #expect(LeaveOpenConversationPolicy.resolvedMode(waConfig) == .visibility)
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: thread,
                config: waConfig,
                accountDefault: inbox
            ) == nil
        )
        #expect(
            LeaveOpenConversationPolicy.shouldRestore(
                lastURL: thread,
                currentURL: inbox,
                config: waConfig
            ) == false
        )
        #expect(
            !LeaveOpenConversationPolicy.shouldKeepExistingLastURL(
                proposing: inbox,
                existingLastURL: thread,
                config: waConfig
            )
        )
    }

    @Test
    func stayModeDoesNotNavigateOrRestore() {
        let stay = LeaveOpenConversationConfig(mode: .stay)
        #expect(LeaveOpenConversationPolicy.resolvedMode(stay) == .stay)
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: thread,
                config: stay,
                accountDefault: inbox
            ) == nil
        )
        #expect(
            LeaveOpenConversationPolicy.shouldRestore(
                lastURL: thread,
                currentURL: inbox,
                config: stay
            ) == false
        )
        #expect(
            !LeaveOpenConversationPolicy.shouldKeepExistingLastURL(
                proposing: inbox,
                existingLastURL: thread,
                config: stay
            )
        )
        #expect(
            !LeaveOpenConversationPolicy.softLeaveReachedList(
                current: inbox,
                config: stay
            )
        )
    }

    @Test
    func leaveThreadNavigatesToAccountDefaultWhenListURLNil() {
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: thread,
                config: igConfig,
                accountDefault: inbox
            ) == inbox
        )
    }

    @Test
    func leaveThreadUsesExplicitListURL() {
        let list = URL(string: "https://www.instagram.com/direct/inbox/?hl=en")!
        let config = LeaveOpenConversationConfig(
            mode: .navigateToList,
            pathContainsAny: ["/direct/t/"],
            listURL: list
        )
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: thread,
                config: config,
                accountDefault: inbox
            ) == list
        )
    }

    @Test
    func leaveInboxStaysPut() {
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: inbox,
                config: igConfig,
                accountDefault: inbox
            ) == nil
        )
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: other,
                config: igConfig,
                accountDefault: inbox
            ) == nil
        )
    }

    @Test
    func alreadyOnListURLReturnsNil() {
        let config = LeaveOpenConversationConfig(
            mode: .navigateToList,
            pathContainsAny: ["/direct/t/"],
            listURL: thread
        )
        #expect(
            LeaveOpenConversationPolicy.listURLIfNeeded(
                current: thread,
                config: config,
                accountDefault: inbox
            ) == nil
        )
    }

    @Test
    func isOpenConversationMatchesPathSubstring() {
        #expect(
            LeaveOpenConversationPolicy.isOpenConversation(
                thread,
                pathContainsAny: ["/direct/t/"]
            )
        )
        #expect(
            !LeaveOpenConversationPolicy.isOpenConversation(
                inbox,
                pathContainsAny: ["/direct/t/"]
            )
        )
    }

    @Test
    func restoreWhenParkedOnList() {
        #expect(
            LeaveOpenConversationPolicy.shouldRestore(
                lastURL: thread,
                currentURL: inbox,
                config: igConfig
            )
        )
    }

    @Test
    func restoreSkippedWhenAlreadyOnThread() {
        #expect(
            !LeaveOpenConversationPolicy.shouldRestore(
                lastURL: thread,
                currentURL: thread,
                config: igConfig
            )
        )
    }

    @Test
    func restoreSkippedWhenLastURLNotOpenConversation() {
        #expect(
            !LeaveOpenConversationPolicy.shouldRestore(
                lastURL: inbox,
                currentURL: inbox,
                config: igConfig
            )
        )
    }

    @Test
    func keepThreadLastURLWhenProposingList() {
        // Race guard: late leave-to-list commit must not replace thread lastURL with inbox.
        #expect(
            LeaveOpenConversationPolicy.shouldKeepExistingLastURL(
                proposing: inbox,
                existingLastURL: thread,
                config: igConfig
            )
        )
        #expect(
            !LeaveOpenConversationPolicy.shouldKeepExistingLastURL(
                proposing: thread,
                existingLastURL: thread,
                config: igConfig
            )
        )
        #expect(
            !LeaveOpenConversationPolicy.shouldKeepExistingLastURL(
                proposing: inbox,
                existingLastURL: inbox,
                config: igConfig
            )
        )
    }

    @Test
    func softLeaveReachedListWhenOffThread() {
        #expect(
            LeaveOpenConversationPolicy.softLeaveReachedList(
                current: inbox,
                config: igConfig
            )
        )
        #expect(
            !LeaveOpenConversationPolicy.softLeaveReachedList(
                current: thread,
                config: igConfig
            )
        )
    }

    @Test
    func softRestoreReachedThreadAcceptsPathEquivalence() {
        let withQuery = URL(string: "https://www.instagram.com/direct/t/123/?hl=en")!
        let noTrailingSlash = URL(string: "https://www.instagram.com/direct/t/123")!
        let otherThread = URL(string: "https://www.instagram.com/direct/t/456/")!
        let paths = ["/direct/t/"]

        #expect(
            LeaveOpenConversationPolicy.softRestoreReachedThread(
                current: thread,
                target: thread,
                pathContainsAny: paths
            )
        )
        #expect(
            LeaveOpenConversationPolicy.softRestoreReachedThread(
                current: withQuery,
                target: thread,
                pathContainsAny: paths
            )
        )
        #expect(
            LeaveOpenConversationPolicy.softRestoreReachedThread(
                current: noTrailingSlash,
                target: thread,
                pathContainsAny: paths
            )
        )
        #expect(
            !LeaveOpenConversationPolicy.softRestoreReachedThread(
                current: inbox,
                target: thread,
                pathContainsAny: paths
            )
        )
        #expect(
            !LeaveOpenConversationPolicy.softRestoreReachedThread(
                current: otherThread,
                target: thread,
                pathContainsAny: paths
            )
        )
    }

    @Test
    func initPathsWithoutModeDefaultsToNavigateToList() {
        // Align with JSON decode back-compat: paths only → navigateToList.
        let pathsOnly = LeaveOpenConversationConfig(pathContainsAny: ["/direct/t/"])
        #expect(pathsOnly.mode == .navigateToList)
        #expect(pathsOnly.pathContainsAny == ["/direct/t/"])

        let empty = LeaveOpenConversationConfig()
        #expect(empty.mode == LeaveOpenConversationMode.none)

        let explicitNone = LeaveOpenConversationConfig(
            mode: .none,
            pathContainsAny: ["/direct/t/"]
        )
        #expect(explicitNone.mode == LeaveOpenConversationMode.none)
    }

    @Test
    func decodeOmitsLeaveOpenConversationAsNil() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/"}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation == nil)
    }

    @Test
    func decodeLeaveOpenConversationDefaultsEmptyPathsToNone() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{}}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.pathContainsAny == [])
        #expect(recipe.leaveOpenConversation?.listURL == nil)
        #expect(recipe.leaveOpenConversation?.mode == LeaveOpenConversationMode.none)
        #expect(recipe.leaveOpenConversation?.navigateStyle == .load)
    }

    @Test
    func decodePathsWithoutModeDefaultsToNavigateToList() throws {
        // Back-compat with Instagram JSON that only set pathContainsAny.
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{"pathContainsAny":["/direct/t/"]}}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.mode == .navigateToList)
        #expect(recipe.leaveOpenConversation?.pathContainsAny == ["/direct/t/"])
        #expect(recipe.leaveOpenConversation?.navigateStyle == .load)
    }

    @Test
    func decodeVisibilityMode() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{"mode":"visibility"}}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.mode == .visibility)
        #expect(recipe.leaveOpenConversation?.navigateStyle == .load)
    }

    @Test
    func decodeStayMode() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{"mode":"stay"}}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.mode == .stay)
        #expect(recipe.leaveOpenConversation?.pathContainsAny == [])
        #expect(recipe.leaveOpenConversation?.navigateStyle == .load)
    }

    @Test
    func decodeExplicitNoneMode() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{"mode":"none"}}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.mode == LeaveOpenConversationMode.none)
    }

    @Test
    func decodeNavigateStyleSoft() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{
           "mode":"navigateToList",
           "pathContainsAny":["/direct/t/"],
           "navigateStyle":"soft"
         }}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.mode == .navigateToList)
        #expect(recipe.leaveOpenConversation?.navigateStyle == .soft)
    }

    @Test
    func visibilityScriptIsIdempotentAndReversibleShape() {
        #expect(LeaveVisibilityScript.hiddenJS.contains("__jsocialVisPatch"))
        #expect(LeaveVisibilityScript.hiddenJS.contains("visibilityState"))
        #expect(LeaveVisibilityScript.hiddenJS.contains("visibilitychange"))
        #expect(LeaveVisibilityScript.hiddenJS.contains("forced = true"))
        #expect(LeaveVisibilityScript.hiddenJS.contains("hasFocus"))
        #expect(LeaveVisibilityScript.hiddenJS.contains("dispatchEvent(new Event('blur'))"))
        #expect(LeaveVisibilityScript.hiddenJS.contains("focusout"))
        #expect(LeaveVisibilityScript.shownJS.contains("__jsocialVisPatch"))
        #expect(LeaveVisibilityScript.shownJS.contains("forced = null"))
        #expect(LeaveVisibilityScript.shownJS.contains("visibilitychange"))
        #expect(LeaveVisibilityScript.shownJS.contains("dispatchEvent(new Event('focus'))"))
        #expect(LeaveVisibilityScript.shownJS.contains("focusin"))
    }

    @Test
    func softAssignJSEscapesURL() {
        let url = URL(string: "https://www.instagram.com/direct/inbox/")!
        let js = LeaveVisibilityScript.softAssignJS(url: url)
        #expect(js.contains("location.assign("))
        #expect(js.contains("https://www.instagram.com/direct/inbox/"))
    }

    @Test
    func stayAwayRestoreJSCallHooksWithFallbacks() {
        #expect(LeaveVisibilityScript.stayAwayJS.contains("__jsocialLeaveAway"))
        #expect(LeaveVisibilityScript.stayAwayJS.contains("no-leave-away"))
        #expect(LeaveVisibilityScript.stayRestoreJS.contains("__jsocialLeaveRestore"))
        #expect(LeaveVisibilityScript.stayRestoreJS.contains("noop"))
    }

    @Test
    func leaveOpenConversationJSPrefersRecipeHook() {
        let url = URL(string: "https://www.instagram.com/direct/inbox/")!
        let marker = "__jsocialLeaveHookMarker_testOnly"
        let withHook = LeaveVisibilityScript.leaveOpenConversationJS(
            leaveScriptSource: """
            window.\(marker) = true;
            window.__jsocialLeaveOpenConversation = function () {};
            """,
            listURL: url
        )
        #expect(withHook.contains(marker))
        #expect(withHook.contains("__jsocialLeaveOpenConversation"))
        #expect(withHook.contains("https://www.instagram.com/direct/inbox/"))

        let without = LeaveVisibilityScript.leaveOpenConversationJS(
            leaveScriptSource: nil,
            listURL: url
        )
        #expect(without.contains("assign-fallback"))
        #expect(without.contains("location.assign("))
        #expect(!without.contains(marker))
    }

    @Test
    func bundledWhatsAppAndInstagramRecipesMatchModes() throws {
        let root = TestSupport.sourceRecipesDirectory()
        let waData = try Data(
            contentsOf: root.appendingPathComponent("whatsApp/recipe.json")
        )
        let igData = try Data(
            contentsOf: root.appendingPathComponent("instagram/recipe.json")
        )
        let wa = try JSONDecoder().decode(Recipe.self, from: waData)
        let ig = try JSONDecoder().decode(Recipe.self, from: igData)
        #expect(wa.leaveOpenConversation?.mode == .visibility)
        #expect(ig.leaveOpenConversation?.mode == .stay)
        #expect(ig.leaveOpenConversation?.pathContainsAny == [])

        let leaveJS = try String(
            contentsOf: root.appendingPathComponent("instagram/leave.js"),
            encoding: .utf8
        )
        #expect(leaveJS.contains("__jsocialLeaveAway"))
        #expect(leaveJS.contains("__jsocialLeaveRestore"))
        #expect(leaveJS.contains("__jsocialIGAway"))
        #expect(leaveJS.contains("mark_seen"))
        #expect(leaveJS.contains("MarkThreadAsRead"))
        #expect(leaveJS.contains("useIGDMarkThreadAsRead"))
        #expect(leaveJS.contains("/seen/"))
        #expect(!leaveJS.contains("__jsocialLeaveOpenConversation"))
        #expect(!leaveJS.contains("__jsocialVisPatch"))
        #expect(!leaveJS.contains("visibilityState"))
        #expect(!leaveJS.contains("document.hasFocus"))
        #expect(RecipeCatalog.shared.leaveScriptSource(forRecipeID: "instagram") != nil)
        #expect(RecipeCatalog.shared.leaveScriptSource(forRecipeID: "whatsApp") == nil)

        let factoryIG = Recipe.factoryDefaults.first { $0.id == RecipeID.instagram }!
        #expect(factoryIG.leaveOpenConversation?.mode == .stay)
    }
}
