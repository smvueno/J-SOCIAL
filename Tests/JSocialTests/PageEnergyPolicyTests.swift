import Foundation
import Testing
@testable import JSocial

@Suite("PageEnergyPolicy")
struct PageEnergyPolicyTests {
    @Test
    func currentGenerationNeedsNoRepair() {
        #expect(
            PageEnergyPolicy.repairAction(
                completed: .freeze,
                completedGeneration: 3,
                currentGeneration: 3,
                desired: .freeze
            ) == nil
        )
        #expect(
            PageEnergyPolicy.repairAction(
                completed: .thaw,
                completedGeneration: 2,
                currentGeneration: 2,
                desired: .thaw
            ) == nil
        )
    }

    @Test
    func staleFreezeAfterThawRequestsRepairThaw() {
        #expect(
            PageEnergyPolicy.repairAction(
                completed: .freeze,
                completedGeneration: 1,
                currentGeneration: 2,
                desired: .thaw
            ) == .thaw
        )
    }

    @Test
    func staleThawAfterFreezeRequestsRepairFreeze() {
        #expect(
            PageEnergyPolicy.repairAction(
                completed: .thaw,
                completedGeneration: 1,
                currentGeneration: 2,
                desired: .freeze
            ) == .freeze
        )
    }

    @Test
    func staleSameActionDoesNotRepair() {
        // Newer same-action request is already in flight — let it finish.
        #expect(
            PageEnergyPolicy.repairAction(
                completed: .freeze,
                completedGeneration: 1,
                currentGeneration: 2,
                desired: .freeze
            ) == nil
        )
    }

    @Test
    func pendingSettleFreezeInvalidatedWhenGenerationBumps() {
        #expect(
            PageEnergyPolicy.shouldRunPendingSettleFreeze(
                scheduledGeneration: 0,
                currentGeneration: 0
            )
        )
        #expect(
            !PageEnergyPolicy.shouldRunPendingSettleFreeze(
                scheduledGeneration: 0,
                currentGeneration: 1
            )
        )
    }
}
