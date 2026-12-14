import Foundation
import Testing
@testable import JSocial

@Suite("ProbeReadyPolicy")
struct ProbeReadyPolicyTests {
    @Test
    func awaitsOnlyWhenUnreadScriptPresent() {
        #expect(!ProbeReadyPolicy.shouldAwaitReady(unreadScriptSource: nil))
        #expect(!ProbeReadyPolicy.shouldAwaitReady(unreadScriptSource: ""))
        #expect(ProbeReadyPolicy.shouldAwaitReady(unreadScriptSource: "window.__jsocialReady = function(){ return true; };"))
    }

    @Test
    func evaluateJSUsesGenericReadyHookOnly() {
        let js = ProbeReadyPolicy.evaluateJS
        #expect(js.contains("__jsocialReady"))
        #expect(!js.contains("__jsocialInstagramReady"))
        #expect(!js.contains("__jsocialGmailReady"))
        #expect(!js.contains("__jsocialWhatsAppReady"))
        #expect(!js.contains("RecipeID"))
    }

    @Test
    func bundledAdaptersExposeGenericReady() throws {
        // Source tree — not RecipeCatalog.shared (parallel overlay tests may mutate App Support).
        let root = TestSupport.sourceRecipesDirectory()
        for id in [
            RecipeID.instagram,
            RecipeID.whatsApp,
            RecipeID.gmail,
        ] {
            let url = root.appendingPathComponent(id).appendingPathComponent("unread.js")
            let source = try String(contentsOf: url, encoding: .utf8)
            #expect(source.contains("__jsocialReady"), "missing __jsocialReady in \(id)")
        }
    }
}
