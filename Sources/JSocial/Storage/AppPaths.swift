import Foundation

enum AppPaths: Sendable {
    static func applicationSupportDirectory(
        fileManager: FileManager = .default
    ) throws -> URL {
        let root = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = root.appendingPathComponent("J-SOCIAL", isDirectory: true)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Where `applicationSupportDirectory` lives, without creating anything.
    static func dataFolderLocation(fileManager: FileManager = .default) -> URL {
        let root = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        )) ?? fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
        return root.appendingPathComponent("J-SOCIAL", isDirectory: true)
    }

    static func accountsFileURL(
        fileManager: FileManager = .default
    ) throws -> URL {
        try applicationSupportDirectory(fileManager: fileManager)
            .appendingPathComponent("accounts.json", isDirectory: false)
    }

    static func preferencesFileURL(
        fileManager: FileManager = .default
    ) throws -> URL {
        try applicationSupportDirectory(fileManager: fileManager)
            .appendingPathComponent("preferences.json", isDirectory: false)
    }

    static func recipesDirectoryURL(
        fileManager: FileManager = .default
    ) throws -> URL {
        let dir = try applicationSupportDirectory(fileManager: fileManager)
            .appendingPathComponent("recipes", isDirectory: true)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Pre-warmed service-icon cache (one PNG/SVG per Simple Icons slug, shared
    /// across every account). Created on first access.
    static func iconCacheDirectory(
        fileManager: FileManager = .default
    ) throws -> URL {
        let dir = try applicationSupportDirectory(fileManager: fileManager)
            .appendingPathComponent("icons", isDirectory: true)
            .appendingPathComponent("_cache", isDirectory: true)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
