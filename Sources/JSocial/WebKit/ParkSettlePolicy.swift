import Foundation

/// Pure gate for marking a parked warm tab settled (skip future nudges).
enum ParkSettlePolicy {
    /// True only when parked, not active, load/reveal ready, usable bounds, and nudge applied or prior.
    static func mayMarkSettled(
        isParked: Bool,
        isActive: Bool,
        isEphemeral: Bool,
        loadReady: Bool,
        hasUsableBounds: Bool,
        nudgeSucceededOrPrior: Bool
    ) -> Bool {
        guard isParked, !isActive, !isEphemeral else { return false }
        guard loadReady else { return false }
        guard hasUsableBounds, nudgeSucceededOrPrior else { return false }
        return true
    }
}
