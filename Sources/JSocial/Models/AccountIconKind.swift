import Foundation

/// How an account appears in the dock.
enum AccountIconKind: String, Codable, CaseIterable, Sendable, Hashable {
    case monogram
    case sfSymbol
    case customImage
}
