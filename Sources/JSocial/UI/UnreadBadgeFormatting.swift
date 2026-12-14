import Foundation

enum UnreadBadgeFormatting {
    /// Returns nil when count is zero (no badge). Otherwise a compact numeric label.
    static func label(for count: Int) -> String? {
        guard count > 0 else { return nil }
        if count > 99 { return "99+" }
        return String(count)
    }
}
