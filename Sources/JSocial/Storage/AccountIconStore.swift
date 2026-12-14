import AppKit
import Foundation
import UniformTypeIdentifiers

/// File layout under `Application Support/J-SOCIAL/icons/`:
/// - `<uuid>.service.png` — auto-fetched brand mark (Simple Icons)
/// - `<uuid>.profile.png` — captured profile picture
/// - `<uuid>.custom.png`  — user-imported image
/// Per-source paths let the editor swap sources without clobbering the previous
/// one (so toggling Service → Profile keeps the service mark until the bridge
/// delivers a new avatar).
enum AccountIconStore {
    static func iconsDirectory(
        fileManager: FileManager = .default
    ) throws -> URL {
        let dir = try AppPaths.applicationSupportDirectory(fileManager: fileManager)
            .appendingPathComponent("icons", isDirectory: true)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func iconFileURL(
        for accountID: UUID,
        source: AccountIconSource,
        fileManager: FileManager = .default
    ) throws -> URL {
        try iconsDirectory(fileManager: fileManager)
            .appendingPathComponent("\(accountID.uuidString).\(fileSuffix(for: source)).png", isDirectory: false)
    }

    static func hasIcon(
        for accountID: UUID,
        source: AccountIconSource,
        fileManager: FileManager = .default
    ) -> Bool {
        guard let url = try? iconFileURL(for: accountID, source: source, fileManager: fileManager) else {
            return false
        }
        return fileManager.fileExists(atPath: url.path)
    }

    static func hasCustomIcon(
        for accountID: UUID,
        fileManager: FileManager = .default
    ) -> Bool {
        hasIcon(for: accountID, source: .customImage, fileManager: fileManager)
    }

    @discardableResult
    static func importImage(
        from source: URL,
        accountID: UUID,
        iconSource: AccountIconSource = .customImage,
        fileManager: FileManager = .default
    ) throws -> URL {
        let destination = try iconFileURL(for: accountID, source: iconSource, fileManager: fileManager)
        guard let image = NSImage(contentsOf: source) else {
            throw AccountStoreError.invalidIcon
        }
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:])
        else {
            throw AccountStoreError.invalidIcon
        }
        try png.write(to: destination, options: .atomic)
        return destination
    }

    /// Write pre-rendered image bytes (PNG/JPEG/etc.) directly. Used by the
    /// service-icon fetcher after SVG→PNG rasterization, and by the profile-picture
    /// bridge after downloading the avatar.
    @discardableResult
    static func importImage(
        data: Data,
        accountID: UUID,
        iconSource: AccountIconSource = .customImage,
        fileManager: FileManager = .default
    ) throws -> URL {
        let destination = try iconFileURL(for: accountID, source: iconSource, fileManager: fileManager)
        // Validate it round-trips through NSImage before persisting.
        guard NSImage(data: data) != nil else {
            throw AccountStoreError.invalidIcon
        }
        try data.write(to: destination, options: .atomic)
        return destination
    }

    static func deleteIcon(
        for accountID: UUID,
        source: AccountIconSource,
        fileManager: FileManager = .default
    ) {
        guard let url = try? iconFileURL(for: accountID, source: source, fileManager: fileManager),
              fileManager.fileExists(atPath: url.path)
        else { return }
        try? fileManager.removeItem(at: url)
    }

    /// Drop every per-account file for this account — used when the account
    /// is removed. The shared slug cache is left alone (other accounts of the
    /// same service still need it).
    static func deleteAllIcons(
        for accountID: UUID,
        fileManager: FileManager = .default
    ) {
        for source in AccountIconSource.allCases where source != .monogram && source != .sfSymbol {
            deleteIcon(for: accountID, source: source, fileManager: fileManager)
        }
    }

    private static func fileSuffix(for source: AccountIconSource) -> String {
        switch source {
        case .serviceIcon: "service"
        case .profilePicture: "profile"
        case .customImage: "custom"
        case .monogram, .sfSymbol: "custom"
        }
    }

    /// One-shot sweep for legacy icon files:
    /// - Bare `<uuid>.png` (pre-per-source scheme) → drop.
    /// - `<uuid>.service.png` (pre-slug-cache scheme) → drop. Service icons
    ///   now live in `icons/_cache/<slug>@1024.png`, shared per slug.
    /// - Corrupt entries in `_cache/` (e.g. CDN error stubs masquerading as PNG/SVG) → drop.
    /// Safe to call repeatedly — already-empty dirs are skipped.
    static func purgeLegacyIconFiles(fileManager: FileManager = .default) {
        guard let dir = try? iconsDirectory(fileManager: fileManager),
              let entries = try? fileManager.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
              )
        else { return }
        for url in entries where url.pathExtension == "png" {
            let name = url.lastPathComponent
            let stem = String(name.dropLast(4)) // strip ".png"
            guard let dot = stem.lastIndex(of: ".") else {
                try? fileManager.removeItem(at: url)
                continue
            }
            let suffix = String(stem[stem.index(after: dot)...])
            switch suffix {
            case "service":
                // Per-account service icon — replaced by the shared slug cache.
                try? fileManager.removeItem(at: url)
            case "profile", "custom":
                // Genuinely per-account; keep.
                continue
            default:
                // Bare `<uuid>.png` from pre-per-source scheme — drop.
                try? fileManager.removeItem(at: url)
            }
        }
        // Drop bogus cache files: real PNGs start with the 8-byte signature,
        // real SVGs with `<svg`. Anything else blocks re-rendering forever.
        let cacheDir = dir.appendingPathComponent("_cache", isDirectory: true)
        guard let cacheEntries = try? fileManager.contentsOfDirectory(
            at: cacheDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return }
        for url in cacheEntries {
            guard let data = try? Data(contentsOf: url), !data.isEmpty else { continue }
            switch url.pathExtension {
            case "png":
                if !ServiceIconCache.isPNG(data) {
                    try? fileManager.removeItem(at: url)
                }
            case "svg":
                if !data.starts(with: Data("<svg".utf8)) {
                    try? fileManager.removeItem(at: url)
                }
            default:
                break
            }
        }
    }
}