import Foundation
import Testing
@testable import JSocial

enum TestSupport {
    static func temporaryDirectory(named name: String = UUID().uuidString) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("JSocialTests", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A store holding two Instagram accounts and one WhatsApp account, in that order.
    /// Its file and any icon files stay under the folder of `fileURL`.
    @MainActor
    static func storeWithSampleAccounts(fileURL: URL) throws -> AccountStore {
        let store = try AccountStore(
            fileURL: fileURL,
            fileManager: IsolatedAppSupportFileManager(root: fileURL.deletingLastPathComponent())
        )
        let instagram = RecipeCatalog.shared.recipe(id: RecipeID.instagram)
        let whatsApp = RecipeCatalog.shared.recipe(id: RecipeID.whatsApp)
        try store.replaceAll([
            Account(recipeID: instagram.id, shortLabel: "Client A", defaultURL: instagram.startURL, sortOrder: 0),
            Account(recipeID: instagram.id, shortLabel: "Client B", defaultURL: instagram.startURL, sortOrder: 1),
            Account(recipeID: whatsApp.id, shortLabel: "Bookings", defaultURL: whatsApp.startURL, sortOrder: 2),
        ])
        return store
    }

    /// Catalog with one overlay recipe, `simple`, that has no `unread.js` and uses the
    /// title / selector fallback the way a user's own minimal recipe would.
    static func catalogWithSimpleUnreadRecipe() throws -> RecipeCatalog {
        let overlay = try temporaryDirectory().appendingPathComponent("recipes", isDirectory: true)
        let folder = overlay.appendingPathComponent("simple", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let json = #"""
        {
          "id": "simple",
          "displayName": "Simple",
          "startURL": "https://example.com/",
          "unread": {
            "titleRegex": "^\\((\\d+)\\)",
            "selectors": ["span[aria-label*='unread message']", "[data-testid='icon-unread-count']"]
          }
        }
        """#
        try Data(json.utf8).write(to: folder.appendingPathComponent("recipe.json"))
        return RecipeCatalog.make(bundleRecipesDirectory: nil, overlayDirectory: overlay)
    }

    /// A bundled recipe read from the repo's recipe folder.
    static func bundledRecipe(_ id: String) throws -> Recipe {
        let url = sourceRecipesDirectory().appendingPathComponent(id).appendingPathComponent("recipe.json")
        return try JSONDecoder().decode(Recipe.self, from: Data(contentsOf: url))
    }

    /// Catalog of the repo's bundled recipes, no overlay.
    static func bundledCatalog() -> RecipeCatalog {
        RecipeCatalog.make(bundleRecipesDirectory: sourceRecipesDirectory(), overlayDirectory: nil)
    }

    /// Repo `Sources/JSocial/Resources/Recipes` (not App Support / not `RecipeCatalog.shared`).
    static func sourceRecipesDirectory(filePath: String = #filePath) -> URL {
        URL(fileURLWithPath: filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/JSocial/Resources/Recipes", isDirectory: true)
    }

    /// Redirects `.applicationSupportDirectory` under `root` so overlay tests never touch real App Support.
    final class IsolatedAppSupportFileManager: FileManager {
        private let appSupportRoot: URL

        init(root: URL) {
            self.appSupportRoot = root.appendingPathComponent(
                "Library/Application Support",
                isDirectory: true
            )
            super.init()
        }

        override func url(
            for directory: FileManager.SearchPathDirectory,
            in domain: FileManager.SearchPathDomainMask,
            appropriateFor url: URL?,
            create shouldCreate: Bool
        ) throws -> URL {
            guard directory == .applicationSupportDirectory else {
                return try super.url(
                    for: directory,
                    in: domain,
                    appropriateFor: url,
                    create: shouldCreate
                )
            }
            if shouldCreate {
                try createDirectory(at: appSupportRoot, withIntermediateDirectories: true)
            }
            return appSupportRoot
        }
    }
}
