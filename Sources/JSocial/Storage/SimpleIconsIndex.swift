import Foundation

/// One Simple Icons brand from the bundled compact index (title + slug only).
struct SimpleIconEntry: Codable, Hashable, Sendable, Identifiable {
    var id: String { slug }
    let title: String
    let slug: String
}

/// Bundled Simple Icons title/slug index (CDN major pin: `@v16`, same as `ServiceIconFetcher`).
enum SimpleIconsIndex {
    /// Matches `ServiceIconFetcher` CDN major (`simple-icons@v16`).
    static let pinnedMajor = "v16"
    static let resourceName = "simple-icons-v16-index"
    /// Cap Form rows so SwiftUI does not materialize thousands of views.
    static let visibleResultLimit = 40

    /// All bundled entries (lazy-loaded once). Empty if the resource is missing.
    static let entries: [SimpleIconEntry] = loadBundled()

    /// Case-insensitive substring match on title and slug. Empty query → no rows (filter-first).
    static func filter(
        _ entries: [SimpleIconEntry],
        query: String,
        limit: Int = visibleResultLimit
    ) -> [SimpleIconEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty, limit > 0 else { return [] }
        var results: [SimpleIconEntry] = []
        results.reserveCapacity(min(limit, 64))
        for entry in entries {
            if entry.title.lowercased().contains(q) || entry.slug.lowercased().contains(q) {
                results.append(entry)
                if results.count >= limit { break }
            }
        }
        return results
    }

    static func filter(query: String, limit: Int = visibleResultLimit) -> [SimpleIconEntry] {
        filter(entries, query: query, limit: limit)
    }

    private static func loadBundled() -> [SimpleIconEntry] {
        guard let bundle = RecipeCatalog.bundledResourceBundle(),
              let url = bundle.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([SimpleIconEntry].self, from: data)
        else {
            return []
        }
        return decoded
    }
}
