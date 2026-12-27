import AppKit
import Foundation
import Testing
@testable import JSocial

/// Service icons are now shared per-slug (one PNG per Simple Icons slug),
/// not per-account. These tests prove the reactivity contract that makes
/// the dock swap placeholder for the real icon the instant the slug's
/// PNG lands on disk:
///   - `readySlugs` is an @Observable set hydrated from disk on init
///   - `isReady(slug:)` reads from it
///   - `cachedImage(for:)` returns the PNG when ready, nil otherwise
///   - `fetchIcon` (when the slug is missing) does NOT write a per-account file
@Suite("ServiceIconSlugReactive")
@MainActor
struct ServiceIconSlugReactiveTests {
    /// Tiny valid PNG (1×1 transparent) used to fake a rendered icon.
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

    /// Random slug for each test. Each test cleans up its cache entry on exit.
    private static func uniqueSlug(_ prefix: String) -> String {
        "\(prefix)_\(UUID().uuidString.prefix(8))".lowercased().replacingOccurrences(of: "-", with: "_")
    }

    @Test
    func cachedImageReturnsNilBeforeRender() {
        let slug = Self.uniqueSlug("not-ready")
        let fetcher = ServiceIconFetcher(session: .shared)
        #expect(!fetcher.isReady(slug: slug))
        #expect(fetcher.cachedImage(for: slug) == nil)
    }

    @Test
    func cachedImageReturnsPNGAfterSlugLandsOnDisk() {
        let slug = Self.uniqueSlug("hydrated")
        defer { ServiceIconCache.writePNG(Data(), forSlug: slug) }

        // Empty cache → fresh fetcher thinks it's not ready.
        ServiceIconCache.writePNG(Data(), forSlug: slug)
        let cold = ServiceIconFetcher(session: .shared)
        #expect(!cold.isReady(slug: slug))
        #expect(cold.cachedImage(for: slug) == nil)

        // Real PNG appears on disk → next fetcher hydrates it.
        ServiceIconCache.writePNG(Self.onePixelPNG, forSlug: slug)
        let warm = ServiceIconFetcher(session: .shared)
        #expect(warm.isReady(slug: slug))
        #expect(warm.cachedImage(for: slug) != nil)
    }

    @Test
    func fetchIconDoesNotWritePerAccountServiceFile() async throws {
        // Use a slug that the renderer will fail on so the test stays offline.
        // The point isn't success — it's that on the failure path nothing
        // leaks into per-account file storage.
        let slug = Self.uniqueSlug("never-rendered")
        let accountID = UUID()
        defer {
            ServiceIconCache.writePNG(Data(), forSlug: slug)
            try? FileManager.default.removeItem(at: perAccountURL(for: accountID))
        }

        let fetcher = ServiceIconFetcher(
            session: .shared,
            renderer: { _ in nil }
        )
        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconKind: .customImage,
            iconValue: "service",
            iconSource: .serviceIcon,
            iconSlug: slug
        )
        _ = await fetcher.fetchIcon(for: account)

        let perAccount = perAccountURL(for: accountID)
        #expect(!FileManager.default.fileExists(atPath: perAccount.path))
    }

    @Test
    func fetchIconIsIdempotentWhenSlugAlreadyReady() async {
        let slug = Self.uniqueSlug("warm")
        defer { ServiceIconCache.writePNG(Data(), forSlug: slug) }

        // Seed the cache + create a fetcher that hydrates it.
        ServiceIconCache.writePNG(Self.onePixelPNG, forSlug: slug)
        let seeded = ServiceIconFetcher(
            session: .shared,
            renderer: { _ in
                Issue.record("renderer invoked when slug was already warm")
                return Self.onePixelPNG
            }
        )
        #expect(seeded.isReady(slug: slug))

        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconKind: .customImage,
            iconValue: "service",
            iconSource: .serviceIcon,
            iconSlug: slug
        )
        let result = await seeded.fetchIcon(for: account)
        #expect(result != nil)
    }

    @Test
    func isReadyIsCaseInsensitive() {
        let slug = Self.uniqueSlug("case")
        let upper = slug.uppercased()
        defer { ServiceIconCache.writePNG(Data(), forSlug: slug) }

        let fetcher = ServiceIconFetcher(session: .shared)
        #expect(!fetcher.isReady(slug: slug))
        #expect(!fetcher.isReady(slug: upper))

        ServiceIconCache.writePNG(Self.onePixelPNG, forSlug: slug)
        let warm = ServiceIconFetcher(session: .shared)
        #expect(warm.isReady(slug: slug))
        #expect(warm.isReady(slug: upper))
    }

    @Test
    func bogusSlugReturnsNil() async {
        // Whitespace-only slug + custom recipe (no recipe fallback) → nothing to fetch.
        let account = Account(
            recipeID: RecipeID.custom,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: "   "
        )
        let fetcher = ServiceIconFetcher(session: .shared)
        let result = await fetcher.fetchIcon(for: account)
        #expect(result == nil)
    }

    /// End-to-end smoke of the user-facing flow: when the slug cache is
    /// already warm (e.g. from `warmCacheIfNeeded` at launch, or from a
    /// previous account of the same service), a new account of that slug
    /// renders instantly with no network call and no extra render.
    @Test
    func secondAccountOfSameServiceInheritsWarmCache() async {
        let slug = Self.uniqueSlug("shared")
        defer {
            ServiceIconCache.writePNG(Data(), forSlug: slug)
        }

        // Pre-warm: simulates the cache being hot from a previous account
        // or from launch-time `warmCacheIfNeeded`.
        ServiceIconCache.writePNG(Self.onePixelPNG, forSlug: slug)

        let fetcher = ServiceIconFetcher(
            session: .shared,
            renderer: { _ in
                Issue.record("renderer must not be called for an already-warm slug")
                return Self.onePixelPNG
            }
        )
        #expect(fetcher.isReady(slug: slug))

        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "Second",
            defaultURL: URL(string: "https://example.com")!,
            iconKind: .customImage,
            iconValue: "service",
            iconSource: .serviceIcon,
            iconSlug: slug
        )
        let url = await fetcher.fetchIcon(for: account)
        #expect(url != nil)
    }

    @Test
    func readySlugsChangesAreObservable() async {
        // Simulate the dock reading the slug after a download finishes:
        // before — `isReady` is false; after `prefetchOne` lands the PNG —
        // `isReady` becomes true without us poking the cache directly.
        let slug = Self.uniqueSlug("observable")
        defer { ServiceIconCache.writePNG(Data(), forSlug: slug) }

        let fetcher = ServiceIconFetcher(
            session: .shared,
            renderer: { _ in Self.onePixelPNG }
        )
        #expect(!fetcher.isReady(slug: slug))

        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconKind: .customImage,
            iconValue: "service",
            iconSource: .serviceIcon,
            iconSlug: slug
        )
        // CDN download likely fails in sandbox; we don't depend on it.
        // The contract is: once the slug's PNG is on disk, isReady flips.
        _ = await fetcher.fetchIcon(for: account)
        if ServiceIconCache.cachedPNG(forSlug: slug) != nil {
            #expect(fetcher.isReady(slug: slug))
            #expect(fetcher.cachedImage(for: slug) != nil)
        } else {
            // No network — slug stays unready; that's the correct fallback.
            #expect(!fetcher.isReady(slug: slug))
        }
    }

    @Test
    func concurrentFetchesOfOneSlugShareOneDownloadAndRender() async throws {
        let slug = "dedupe_\(UUID().uuidString.prefix(8))".lowercased()
        defer {
            try? ServiceIconCache.pngURL(forSlug: slug).map(FileManager.default.removeItem(at:))
            try? ServiceIconCache.svgURL(forSlug: slug).map(FileManager.default.removeItem(at:))
        }
        let counter = CallCounter()
        let fetcher = ServiceIconFetcher(
            session: .shared,
            renderer: { _ in
                counter.renders += 1
                await Task.yield()
                return Self.onePixelPNG
            },
            downloader: { _ in
                counter.downloads += 1
                return Data("<svg/>".utf8)
            }
        )
        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: slug
        )
        let first = Task { await fetcher.fetchIcon(for: account) }
        let second = Task { await fetcher.fetchIcon(for: account) }
        let urls = [await first.value, await second.value]

        #expect(counter.downloads == 1)
        #expect(counter.renders == 1)
        #expect(urls.allSatisfy { $0 != nil })
        #expect(fetcher.isReady(slug: slug))
        #expect(!fetcher.isInflight(slug: slug))
    }

    @Test
    func failedRenderClearsInflightSoRetryRuns() async {
        let slug = "retry_\(UUID().uuidString.prefix(8))".lowercased()
        defer { try? ServiceIconCache.svgURL(forSlug: slug).map(FileManager.default.removeItem(at:)) }
        let counter = CallCounter()
        let fetcher = ServiceIconFetcher(
            session: .shared,
            renderer: { _ in nil },
            downloader: { _ in
                counter.downloads += 1
                return Data("<svg/>".utf8)
            }
        )
        let account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: slug
        )
        #expect(await fetcher.fetchIcon(for: account) == nil)
        #expect(fetcher.didFail(slug: slug))
        #expect(!fetcher.isInflight(slug: slug))
        #expect(await fetcher.fetchIcon(for: account) == nil)
        #expect(counter.downloads == 2)
    }

    /// A corrupt PNG on disk must not block re-fetching: hydrate drops it
    /// so the warm cycle picks the slug up again.
    @Test
    func hydrateDropsCorruptPNGs() throws {
        let slug = Self.uniqueSlug("corrupt")
        let url = try #require(ServiceIconCache.pngURL(forSlug: slug))
        defer { try? FileManager.default.removeItem(at: url) }

        // Write a PNG that fails the magic-byte check.
        try Data("not-a-png".utf8).write(to: url)
        let fetcher = ServiceIconFetcher(session: .shared)
        #expect(!fetcher.isReady(slug: slug))
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    private func perAccountURL(for id: UUID) -> URL {
        // Force-resolve via the public API so the test doesn't drift if the
        // path scheme ever changes.
        // swiftlint:disable:next force_try
        try! AccountIconStore.iconFileURL(for: id, source: .serviceIcon)
    }
}

@MainActor
private final class CallCounter {
    var downloads = 0
    var renders = 0
}
