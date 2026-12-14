import Foundation
import Testing
@testable import JSocial

@Suite("AccountIconStorePurge")
struct AccountIconStorePurgeTests {
    /// Bogus files left in the production cache (e.g. a 3-byte CDN error body)
    /// must be wiped on the next `purgeLegacyIconFiles()` so the icon refetch path
    /// isn't permanently short-circuited. Isolated App Support avoids racing
    /// other suites that also touch `icons/_cache`.
    @Test
    func purgeRemovesBogusCacheFiles() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)
        let cache = try AppPaths.iconCacheDirectory(fileManager: fm)

        let bogusPNG = cache.appendingPathComponent("jsocial-test-bogus.png")
        let bogusSVG = cache.appendingPathComponent("jsocial-test-bogus.svg")
        let goodPNG = cache.appendingPathComponent("jsocial-test-good@1024.png")
        let goodSVG = cache.appendingPathComponent("jsocial-test-good.svg")
        try Data("stub".utf8).write(to: bogusPNG)
        try Data("instagram".utf8).write(to: bogusSVG)
        try Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01]).write(to: goodPNG)
        try Data("<svg/>".utf8).write(to: goodSVG)

        AccountIconStore.purgeLegacyIconFiles(fileManager: fm)

        #expect(!fm.fileExists(atPath: bogusPNG.path))
        #expect(!fm.fileExists(atPath: bogusSVG.path))
        #expect(fm.fileExists(atPath: goodPNG.path))
        #expect(fm.fileExists(atPath: goodSVG.path))
    }

    /// Pre-slug-cache era wrote a per-account `<uuid>.service.png`. After the
    /// migration to the shared slug cache, those files are dead weight —
    /// the dock reads from `icons/_cache/<slug>@1024.png`. The purge must
    /// remove them while keeping profile/custom per-account files intact.
    /// Isolated root so this cannot delete another suite's live `.service.png`.
    @Test
    func purgeRemovesPerAccountServiceFiles() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)
        let iconsDir = try AccountIconStore.iconsDirectory(fileManager: fm)

        let accountID = UUID()
        let serviceFile = iconsDir.appendingPathComponent("\(accountID.uuidString).service.png")
        let profileFile = iconsDir.appendingPathComponent("\(accountID.uuidString).profile.png")
        let customFile = iconsDir.appendingPathComponent("\(accountID.uuidString).custom.png")
        try Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00]).write(to: serviceFile)
        try Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00]).write(to: profileFile)
        try Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00]).write(to: customFile)

        AccountIconStore.purgeLegacyIconFiles(fileManager: fm)

        #expect(!fm.fileExists(atPath: serviceFile.path))
        #expect(fm.fileExists(atPath: profileFile.path))
        #expect(fm.fileExists(atPath: customFile.path))
    }
}
