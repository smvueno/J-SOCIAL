import Foundation

/// Soft-freeze vs thaw request for warm-tab page energy.
enum PageEnergyAction: Equatable, Sendable {
    case freeze
    case thaw
}

/// Pure rules for ignoring stale freeze/thaw completions and repairing DOM races.
enum PageEnergyPolicy {
    /// When a completed op's generation is stale and the latest desired action differs,
    /// re-apply that desired action (late freeze must not stick after a newer thaw).
    static func repairAction(
        completed: PageEnergyAction,
        completedGeneration: UInt64,
        currentGeneration: UInt64,
        desired: PageEnergyAction?
    ) -> PageEnergyAction? {
        guard completedGeneration != currentGeneration else { return nil }
        guard let desired, desired != completed else { return nil }
        return desired
    }

    /// True when a scheduled settle-freeze may still run (generation unchanged since schedule).
    static func shouldRunPendingSettleFreeze(
        scheduledGeneration: UInt64,
        currentGeneration: UInt64
    ) -> Bool {
        scheduledGeneration == currentGeneration
    }
}
