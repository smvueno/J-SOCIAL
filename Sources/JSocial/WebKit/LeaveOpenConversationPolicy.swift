import Foundation

/// How leaving an open conversation behaves (recipe-driven).
enum LeaveOpenConversationMode: String, Codable, Sendable, Equatable, Hashable {
    /// Fake Page Visibility hidden; keep URL. Used by WhatsApp.
    case visibility
    /// Stay on current URL; recipe `leave.js` away/restore hooks suppress Read.
    /// Used by Instagram.
    case stay
    /// No leave action (park/freeze only).
    case none
}

/// Recipe knobs for leave-open-conversation behavior (optional; missing = off).
struct LeaveOpenConversationConfig: Codable, Equatable, Sendable, Hashable {
    var mode: LeaveOpenConversationMode

    init(mode: LeaveOpenConversationMode) {
        self.mode = mode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawMode = try c.decodeIfPresent(String.self, forKey: .mode)
        let hasPaths = !(try c.decodeIfPresent([String].self, forKey: .pathContainsAny) ?? []).isEmpty
        guard let mode = LeaveOpenConversationPolicy.decodedMode(raw: rawMode, hasPaths: hasPaths) else {
            throw DecodingError.dataCorruptedError(
                forKey: .mode,
                in: c,
                debugDescription: "Unknown leave mode \(rawMode ?? "")"
            )
        }
        self.mode = mode
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mode, forKey: .mode)
    }

    private enum CodingKeys: String, CodingKey {
        case mode, pathContainsAny
    }
}

enum LeaveOpenConversationPolicy {
    /// Effective mode when config is missing → `.none`.
    static func resolvedMode(_ config: LeaveOpenConversationConfig?) -> LeaveOpenConversationMode {
        config?.mode ?? .none
    }

    /// Mode from a saved recipe. The removed `navigateToList` mode, written out or implied by
    /// a `pathContainsAny` list without a mode, loads as `stay`: both hand the site-specific
    /// part to the recipe's `leave.js`, and it is the move the bundled Instagram recipe made.
    /// `nil` for an unknown mode name.
    static func decodedMode(raw: String?, hasPaths: Bool) -> LeaveOpenConversationMode? {
        guard let raw else { return hasPaths ? .stay : LeaveOpenConversationMode.none }
        if raw == removedNavigateToListMode { return .stay }
        return LeaveOpenConversationMode(rawValue: raw)
    }

    private static let removedNavigateToListMode = "navigateToList"
}
