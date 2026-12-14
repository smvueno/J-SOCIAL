import Foundation
import Testing
@testable import JSocial

@Suite("ServiceIconFetcher")
struct ServiceIconFetcherTests {
    @Test
    @MainActor
    func missingSlugReturnsNil() async {
        // Custom recipe has no iconSlug — nothing to fetch.
        let account = Account(
            recipeID: RecipeID.custom,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: nil
        )
        let fetcher = ServiceIconFetcher(session: .shared)
        let result = await fetcher.fetchIcon(for: account)
        #expect(result == nil)
    }

    @Test
    @MainActor
    func fetchIconFallsBackGracefullyOnRendererFailure() async {
        // Use a slug that's never pre-warmed so the cache-miss path runs
        // (the renderer mock below would otherwise be bypassed by a hot cache).
        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: "jsocial-renderer-failure-test-slug"
        )
        // Renderer always fails — simulates a broken WKWebView install or render crash.
        let fetcher = ServiceIconFetcher(
            session: .shared,
            renderer: { _ in nil }
        )
        let result = await fetcher.fetchIcon(for: account)
        #expect(result == nil)
    }

    @Test
    func simpleIconsSlugIsLowercasedAndTrimmed() {
        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: "  Instagram  "
        )
        let slug = ServiceIconCatalog.simpleIconsSlug(for: account)
        #expect(slug == "instagram")
    }

    @Test
    func emptySlugFallsBackToRecipe() {
        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: "   "
        )
        #expect(ServiceIconCatalog.simpleIconsSlug(for: account) == "instagram")
    }

    @Test
    func emptySlugWithCustomRecipeReturnsNil() {
        let account = Account(
            recipeID: RecipeID.custom,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: "   "
        )
        #expect(ServiceIconCatalog.simpleIconsSlug(for: account) == nil)
    }
}

@Suite("AccountIconStore")
struct AccountIconStoreTests {
    /// Shared App Support is racy with `purgeLegacyIconFiles` (deletes all
    /// `*.service.png`). Keep icon I/O under an isolated root.
    private static let onePixelPNG: Data = Data([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x62, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
    ])

    @Test
    func importImageFromDataRoundTrips() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)
        let accountID = UUID()
        let url = try AccountIconStore.importImage(
            data: Self.onePixelPNG,
            accountID: accountID,
            fileManager: fm
        )
        #expect(fm.fileExists(atPath: url.path))
        let readBack = try Data(contentsOf: url)
        #expect(readBack == Self.onePixelPNG)
        AccountIconStore.deleteAllIcons(for: accountID, fileManager: fm)
    }

    @Test
    func invalidImageBytesThrow() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)
        let accountID = UUID()
        let bogus = Data("not an image".utf8)
        #expect(throws: AccountStoreError.invalidIcon) {
            _ = try AccountIconStore.importImage(data: bogus, accountID: accountID, fileManager: fm)
        }
    }

    @Test
    func perSourcePathsAreIndependent() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)
        let accountID = UUID()

        let serviceURL = try AccountIconStore.importImage(
            data: Self.onePixelPNG,
            accountID: accountID,
            iconSource: .serviceIcon,
            fileManager: fm
        )
        let profileURL = try AccountIconStore.importImage(
            data: Self.onePixelPNG,
            accountID: accountID,
            iconSource: .profilePicture,
            fileManager: fm
        )

        #expect(serviceURL != profileURL)
        #expect(fm.fileExists(atPath: serviceURL.path))
        #expect(fm.fileExists(atPath: profileURL.path))

        // Deleting the service file must not touch the profile file.
        AccountIconStore.deleteIcon(for: accountID, source: .serviceIcon, fileManager: fm)
        #expect(!fm.fileExists(atPath: serviceURL.path))
        #expect(fm.fileExists(atPath: profileURL.path))

        AccountIconStore.deleteAllIcons(for: accountID, fileManager: fm)
    }
}
