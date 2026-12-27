import Foundation
import Testing
@testable import JSocial

@Suite("RecipeCatalog own unread script")
struct RecipeCatalogOwnUnreadScriptTests {
    @Test
    func sharedWatchAloneDoesNotCountAsOwnScript() throws {
        let root = try TestSupport.temporaryDirectory(named: "own-unread-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)

        #expect(RecipeCatalog.shared.unreadScriptSource(forRecipeID: RecipeID.custom, fileManager: fm) != nil)
        #expect(!RecipeCatalog.shared.hasOwnUnreadScript(forRecipeID: RecipeID.custom, fileManager: fm))
        #expect(RecipeCatalog.shared.hasOwnUnreadScript(forRecipeID: RecipeID.gmail, fileManager: fm))
    }
}
