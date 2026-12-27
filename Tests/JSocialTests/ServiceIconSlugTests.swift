import Foundation
import Testing
@testable import JSocial

@Suite("ServiceIconSlug")
struct ServiceIconSlugTests {
    @Test
    func realSlugsAreAccepted() {
        for slug in ["gmail", "1and1", "e", "dotnet", "simple_icons"] {
            #expect(ServiceIconSlug.isValid(slug), "\(slug)")
        }
    }

    @Test
    func everyBundledSlugIsAccepted() {
        #expect(!SimpleIconsIndex.entries.isEmpty)
        #expect(SimpleIconsIndex.entries.allSatisfy { ServiceIconSlug.isValid($0.slug) })
    }

    @Test
    func pathsAndOtherCharactersAreRejected() {
        for slug in ["", "../x", "a/b", "..", "a.b", "a b", "Gmail", "a?b", "a%2fb", "ü", "a\\b", "~"] {
            #expect(!ServiceIconSlug.isValid(slug), "\(slug)")
        }
    }

    @Test
    func invalidSlugBuildsNoCachePath() {
        #expect(ServiceIconCache.svgURL(forSlug: "../x") == nil)
        #expect(ServiceIconCache.pngURL(forSlug: "../x") == nil)
    }
}

@Suite("ServiceIconFetcher slug and size guards")
@MainActor
struct ServiceIconFetcherGuardTests {
    @MainActor
    final class Calls {
        var downloaded: [String] = []
        var rendered = 0
    }

    private func account(slug: String) -> Account {
        Account(
            recipeID: RecipeID.custom,
            shortLabel: "T",
            defaultURL: URL(string: "https://example.com")!,
            iconSlug: slug
        )
    }

    @Test
    func invalidSlugNeverReachesTheDownloader() async {
        let calls = Calls()
        let fetcher = ServiceIconFetcher(
            renderer: { _ in await MainActor.run { calls.rendered += 1 }; return nil },
            downloader: { slug in await MainActor.run { calls.downloaded.append(slug) }; return nil }
        )

        #expect(await fetcher.fetchIcon(for: account(slug: "../escape")) == nil)
        await fetcher.refetch(slug: "../escape")

        #expect(calls.downloaded.isEmpty)
        #expect(calls.rendered == 0)
    }

    @Test
    func oversizedDownloadIsRejectedBeforeRendering() async {
        let calls = Calls()
        let fetcher = ServiceIconFetcher(
            renderer: { _ in await MainActor.run { calls.rendered += 1 }; return nil },
            downloader: { _ in Data(count: ServiceIconFetcher.maxSVGBytes + 1) }
        )

        #expect(await fetcher.fetchIcon(for: account(slug: "jsocial_oversized_test")) == nil)
        #expect(calls.rendered == 0)
        #expect(fetcher.didFail(slug: "jsocial_oversized_test"))
    }
}
