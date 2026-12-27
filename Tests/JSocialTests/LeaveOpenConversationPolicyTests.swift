import Foundation
import Testing
@testable import JSocial

@Suite("LeaveOpenConversationPolicy")
struct LeaveOpenConversationPolicyTests {
    @Test
    func missingConfigMeansOff() {
        #expect(LeaveOpenConversationPolicy.resolvedMode(nil) == LeaveOpenConversationMode.none)
        #expect(LeaveOpenConversationPolicy.resolvedMode(LeaveOpenConversationConfig(mode: .visibility)) == .visibility)
    }

    @Test
    func removedNavigateToListLoadsAsStay() {
        #expect(LeaveOpenConversationPolicy.decodedMode(raw: "navigateToList", hasPaths: true) == .stay)
        #expect(LeaveOpenConversationPolicy.decodedMode(raw: "navigateToList", hasPaths: false) == .stay)
        #expect(LeaveOpenConversationPolicy.decodedMode(raw: nil, hasPaths: true) == .stay)
        #expect(LeaveOpenConversationPolicy.decodedMode(raw: nil, hasPaths: false) == LeaveOpenConversationMode.none)
        #expect(LeaveOpenConversationPolicy.decodedMode(raw: "none", hasPaths: true) == LeaveOpenConversationMode.none)
        #expect(LeaveOpenConversationPolicy.decodedMode(raw: "visibility", hasPaths: false) == .visibility)
        #expect(LeaveOpenConversationPolicy.decodedMode(raw: "sideways", hasPaths: false) == nil)
    }

    @Test
    func oldOverlayRecipesWithNavigateToListStillLoad() throws {
        let explicit = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{
           "mode":"navigateToList",
           "pathContainsAny":["/direct/t/"],
           "listURL":"https://example.com/inbox/",
           "navigateStyle":"soft"
         }}
        """
        let pathsOnly = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{"pathContainsAny":["/direct/t/"]}}
        """
        for json in [explicit, pathsOnly] {
            let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
            #expect(recipe.leaveOpenConversation?.mode == .stay)
        }
    }

    @Test
    func unknownLeaveModeIsRejected() {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{"mode":"sideways"}}
        """
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        }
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
    func decodeEmptyObjectIsNone() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{}}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.mode == LeaveOpenConversationMode.none)
    }

    @Test
    func decodeVisibilityMode() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{"mode":"visibility"}}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.mode == .visibility)
    }

    @Test
    func decodeStayMode() throws {
        let json = """
        {"id":"x","displayName":"X","startURL":"https://example.com/",
         "leaveOpenConversation":{"mode":"stay"}}
        """
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(json.utf8))
        #expect(recipe.leaveOpenConversation?.mode == .stay)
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
    func stayAwayRestoreJSCallHooksWithFallbacks() {
        #expect(LeaveVisibilityScript.stayAwayJS.contains("__jsocialLeaveAway"))
        #expect(LeaveVisibilityScript.stayAwayJS.contains("no-leave-away"))
        #expect(LeaveVisibilityScript.stayRestoreJS.contains("__jsocialLeaveRestore"))
        #expect(LeaveVisibilityScript.stayRestoreJS.contains("noop"))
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

        let bundledIG = try TestSupport.bundledRecipe(RecipeID.instagram)
        #expect(bundledIG.leaveOpenConversation?.mode == .stay)
    }
}
