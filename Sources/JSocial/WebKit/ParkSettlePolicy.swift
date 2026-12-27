import Foundation

/// Pure gate for marking a parked, non-active, kept-warm tab settled (skip future nudges).
enum ParkSettlePolicy {
    static func mayMarkSettled(
        loadReady: Bool,
        hasUsableBounds: Bool,
        nudgeSucceededOrPrior: Bool
    ) -> Bool {
        loadReady && hasUsableBounds && nudgeSucceededOrPrior
    }
}
