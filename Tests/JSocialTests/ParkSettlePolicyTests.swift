import Foundation
import Testing
@testable import JSocial

@Suite("ParkSettlePolicy")
struct ParkSettlePolicyTests {
    @Test
    func notParkedIsFalse() {
        #expect(
            !ParkSettlePolicy.mayMarkSettled(
                isParked: false,
                isActive: false,
                isEphemeral: false,
                loadReady: true,
                hasUsableBounds: true,
                nudgeSucceededOrPrior: true
            )
        )
    }

    @Test
    func activeIsFalse() {
        #expect(
            !ParkSettlePolicy.mayMarkSettled(
                isParked: true,
                isActive: true,
                isEphemeral: false,
                loadReady: true,
                hasUsableBounds: true,
                nudgeSucceededOrPrior: true
            )
        )
    }

    @Test
    func ephemeralIsFalse() {
        #expect(
            !ParkSettlePolicy.mayMarkSettled(
                isParked: true,
                isActive: false,
                isEphemeral: true,
                loadReady: true,
                hasUsableBounds: true,
                nudgeSucceededOrPrior: true
            )
        )
    }

    @Test
    func loadingNotRevealReadyIsFalse() {
        #expect(
            !ParkSettlePolicy.mayMarkSettled(
                isParked: true,
                isActive: false,
                isEphemeral: false,
                loadReady: false,
                hasUsableBounds: true,
                nudgeSucceededOrPrior: true
            )
        )
    }

    @Test
    func loadedButTinyBoundsIsFalse() {
        #expect(
            !ParkSettlePolicy.mayMarkSettled(
                isParked: true,
                isActive: false,
                isEphemeral: false,
                loadReady: true,
                hasUsableBounds: false,
                nudgeSucceededOrPrior: true
            )
        )
    }

    @Test
    func loadedUsableAndNudgedIsTrue() {
        #expect(
            ParkSettlePolicy.mayMarkSettled(
                isParked: true,
                isActive: false,
                isEphemeral: false,
                loadReady: true,
                hasUsableBounds: true,
                nudgeSucceededOrPrior: true
            )
        )
    }

    @Test
    func revealReadyUsableAndPriorNudgedIsTrue() {
        #expect(
            ParkSettlePolicy.mayMarkSettled(
                isParked: true,
                isActive: false,
                isEphemeral: false,
                loadReady: true,
                hasUsableBounds: true,
                nudgeSucceededOrPrior: true
            )
        )
    }

    @Test
    func usableButNudgeFailedIsFalse() {
        #expect(
            !ParkSettlePolicy.mayMarkSettled(
                isParked: true,
                isActive: false,
                isEphemeral: false,
                loadReady: true,
                hasUsableBounds: true,
                nudgeSucceededOrPrior: false
            )
        )
    }
}
