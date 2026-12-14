import Foundation
import Testing
@testable import JSocial

@Suite("SimpleIconsIndex")
struct SimpleIconsIndexTests {
    @Test
    func bundledIndexLoadsWithoutNetwork() {
        let entries = SimpleIconsIndex.entries
        #expect(entries.count > 1000)
        #expect(entries.allSatisfy { !$0.title.isEmpty && !$0.slug.isEmpty })
        #expect(SimpleIconsIndex.pinnedMajor == "v16")
        // Compact index must not carry SVG payloads.
        let sample = try! JSONEncoder().encode(Array(entries.prefix(3)))
        let asString = String(decoding: sample, as: UTF8.self)
        #expect(!asString.contains("<svg"))
        #expect(!asString.contains("\"path\""))
    }

    @Test
    func filterMatchesTitleAndSlugCaseInsensitive() {
        let catalog: [SimpleIconEntry] = [
            SimpleIconEntry(title: "Gmail", slug: "gmail"),
            SimpleIconEntry(title: "WhatsApp", slug: "whatsapp"),
            SimpleIconEntry(title: "Instagram", slug: "instagram"),
        ]
        let byTitle = SimpleIconsIndex.filter(catalog, query: "WHATS")
        #expect(byTitle.map(\.slug) == ["whatsapp"])

        let bySlug = SimpleIconsIndex.filter(catalog, query: "Gmai")
        #expect(bySlug.map(\.slug) == ["gmail"])

        #expect(SimpleIconsIndex.filter(catalog, query: "   ").isEmpty)
        #expect(SimpleIconsIndex.filter(catalog, query: "").isEmpty)
    }

    @Test
    func filterRespectsVisibleCap() {
        let catalog = (0..<100).map { i in
            SimpleIconEntry(title: "Brand \(i)", slug: "brand\(i)")
        }
        let capped = SimpleIconsIndex.filter(catalog, query: "brand", limit: 10)
        #expect(capped.count == 10)
    }

    @Test
    func selectingSlugUpdatesDraftResolvedSlug() {
        var draft = AccountDraft.new(recipeID: RecipeID.custom)
        draft.iconSource = .serviceIcon
        draft.iconSlugText = "whatsapp"
        #expect(draft.resolvedIconSlug() == "whatsapp")
        #expect(draft.trimmedIconSlug == "whatsapp")
    }

    @Test
    func bundledFilterFindsKnownBrands() {
        let gmail = SimpleIconsIndex.filter(query: "gmail")
        #expect(gmail.contains(where: { $0.slug == "gmail" }))
        let whats = SimpleIconsIndex.filter(query: "whats")
        #expect(whats.contains(where: { $0.slug == "whatsapp" }))
    }
}
