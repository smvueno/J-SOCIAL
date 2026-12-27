import Foundation
import Testing
@testable import JSocial

@Suite("ProbeReadyPolicy")
struct ProbeReadyPolicyTests {
    @Test
    func noWaitWithoutRecipeOwnUnreadScript() {
        #expect(ProbeReadyPolicy.readyWait(recipeHasOwnUnreadScript: false, followsFreshLoad: true) == nil)
        #expect(ProbeReadyPolicy.readyWait(recipeHasOwnUnreadScript: false, followsFreshLoad: false) == nil)
    }

    @Test
    func settledPageWaitsBrieflyFreshLoadWaitsLonger() throws {
        let settled = try #require(
            ProbeReadyPolicy.readyWait(recipeHasOwnUnreadScript: true, followsFreshLoad: false)
        )
        let fresh = try #require(
            ProbeReadyPolicy.readyWait(recipeHasOwnUnreadScript: true, followsFreshLoad: true)
        )
        #expect(settled <= .seconds(5))
        #expect(fresh > settled)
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
