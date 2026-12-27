import Foundation
import Testing
@testable import JSocial

@Suite("ParkSettlePolicy")
struct ParkSettlePolicyTests {
    @Test
    func loadingNotRevealReadyIsFalse() {
        #expect(!ParkSettlePolicy.mayMarkSettled(loadReady: false, hasUsableBounds: true, nudgeSucceededOrPrior: true))
    }

    @Test
    func loadedButTinyBoundsIsFalse() {
        #expect(!ParkSettlePolicy.mayMarkSettled(loadReady: true, hasUsableBounds: false, nudgeSucceededOrPrior: true))
    }

    @Test
    func usableButNudgeFailedIsFalse() {
        #expect(!ParkSettlePolicy.mayMarkSettled(loadReady: true, hasUsableBounds: true, nudgeSucceededOrPrior: false))
    }

    @Test
    func loadedUsableAndNudgedIsTrue() {
        #expect(ParkSettlePolicy.mayMarkSettled(loadReady: true, hasUsableBounds: true, nudgeSucceededOrPrior: true))
    }
}
