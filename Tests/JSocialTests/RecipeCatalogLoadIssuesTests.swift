import Foundation
import Testing
@testable import JSocial

@Suite("RecipeCatalogLoadIssues")
struct RecipeCatalogLoadIssuesTests {
    @Test
    func reportsInvalidJSON() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("jsocial-load-\(UUID().uuidString)", isDirectory: true)
        let bad = root.appendingPathComponent("recipes/broken", isDirectory: true)
        try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("{not-json".utf8).write(to: bad.appendingPathComponent("recipe.json"))

        let catalog = RecipeCatalog.make(
            bundleRecipesDirectory: nil,
            overlayDirectory: root.appendingPathComponent("recipes")
        )
        #expect(catalog.loadIssues.contains { $0.folder == "broken" && $0.reason.contains("invalid") })
    }

    @Test
    func reportsFolderIdMismatch() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("jsocial-load-\(UUID().uuidString)", isDirectory: true)
        let dir = root.appendingPathComponent("recipes/my-slack", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let recipe = Recipe(
            id: "slack",
            displayName: "Slack",
            groupId: AccountGroup.customID,
            startURL: URL(string: "https://app.slack.com/")!,
            userAgent: .chrome,
            iconSymbol: "number",
            monogram: "SL"
        )
        try JSONEncoder().encode(recipe).write(to: dir.appendingPathComponent("recipe.json"))

        let catalog = RecipeCatalog.make(
            bundleRecipesDirectory: nil,
            overlayDirectory: root.appendingPathComponent("recipes")
        )
        #expect(catalog.recipe(id: "slack").displayName == "Slack")
        #expect(catalog.loadIssues.contains {
            $0.folder == "my-slack" && $0.reason.contains("does not match")
        })
    }

    @Test
    func reportsMissingProfileAdapter() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("jsocial-load-\(UUID().uuidString)", isDirectory: true)
        let dir = root.appendingPathComponent("recipes/nopic", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        var recipe = Recipe(
            id: "nopic",
            displayName: "No Pic",
            groupId: AccountGroup.customID,
            startURL: URL(string: "https://example.com/")!,
            userAgent: .chrome,
            iconSymbol: "globe",
            monogram: "NP",
            profilePicture: true
        )
        try JSONEncoder().encode(recipe).write(to: dir.appendingPathComponent("recipe.json"))

        let catalog = RecipeCatalog.make(
            bundleRecipesDirectory: nil,
            overlayDirectory: root.appendingPathComponent("recipes")
        )
        #expect(catalog.loadIssues.contains {
            $0.folder == "nopic" && $0.reason.contains("profilePicture.js")
        })
    }
}
