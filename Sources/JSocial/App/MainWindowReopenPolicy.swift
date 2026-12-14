import Foundation

/// Stable SwiftUI scene id for the single main content window.
enum MainWindowScene {
    static let id = "jsocial.main"
}

/// Pure decision for Dock / Finder reopen (unit-testable).
/// Park windows are never candidates — callers must filter them out first.
enum MainWindowReopenPolicy {
    enum Action: Equatable, Sendable {
        /// Miniaturized main window — deminiaturize + order front.
        case deminiaturizeAndFront
        /// Existing main window (possibly ordered out / not key) — order front.
        case orderFront
        /// No main window (e.g. red-X close while app stayed alive) — open via SwiftUI.
        case openNew
    }

    static func action(hasMainWindow: Bool, isMiniaturized: Bool) -> Action {
        guard hasMainWindow else { return .openNew }
        if isMiniaturized { return .deminiaturizeAndFront }
        return .orderFront
    }
}
