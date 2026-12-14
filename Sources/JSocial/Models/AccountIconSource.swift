import Foundation

/// Where the dock icon comes from. Stored on `Account`; persisted alongside legacy
/// `iconKind`/`iconValue` so older accounts.json files round-trip without losing settings.
enum AccountIconSource: String, Codable, CaseIterable, Sendable, Hashable {
    /// Auto-fetched brand logo from Simple Icons (default for new accounts).
    case serviceIcon
    /// User's profile picture, captured by a recipe's JS provider.
    case profilePicture
    /// Letter monogram (e.g. "IG").
    case monogram
    /// Built-in SF Symbol name.
    case sfSymbol
    /// User-imported image stored in App Support.
    case customImage
}
