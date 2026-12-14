import Foundation
import Testing

enum TestSupport {
    static func temporaryDirectory(named name: String = UUID().uuidString) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("JSocialTests", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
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
    final class IsolatedAppSupportFileManager: FileManager, @unchecked Sendable {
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
