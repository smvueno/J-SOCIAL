import AppKit
import Foundation

@MainActor
final class DockBadgeCoordinator {
    private let application: NSApplication

    init(application: NSApplication = .shared) {
        self.application = application
    }

    func update(total: Int) {
        let badge = Self.badgeLabel(for: total)
        application.dockTile.badgeLabel = badge
        application.dockTile.display()
    }

    nonisolated static func badgeLabel(for total: Int) -> String? {
        guard total > 0 else { return nil }
        return String(total)
    }
}
