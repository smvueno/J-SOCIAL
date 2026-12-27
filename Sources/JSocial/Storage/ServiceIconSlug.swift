import Foundation

/// Simple Icons slugs use only lowercase letters, digits and underscores (every slug in the
/// bundled index does). Anything else is refused before it can become a URL or a file name.
enum ServiceIconSlug {
    private static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789_")

    static func isValid(_ slug: String) -> Bool {
        !slug.isEmpty && slug.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}
