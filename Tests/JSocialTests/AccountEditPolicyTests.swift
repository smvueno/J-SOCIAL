import Foundation
import Testing
@testable import JSocial

@Suite("AccountEditPolicy")
struct AccountEditPolicyTests {
    private func account(
        url: String = "https://web.whatsapp.com/",
        recipeID: String = RecipeID.whatsApp,
        policy: AccountKeepAlivePolicy = .smartWarm
    ) -> Account {
        Account(
            recipeID: recipeID,
            shortLabel: "A",
            defaultURL: URL(string: url)!,
            sortOrder: 0,
            keepAlivePolicy: policy,
            checkIntervalSeconds: 300,
            idleCoolSeconds: 600
        )
    }

    private func edited(_ base: Account, _ change: (inout Account) -> Void) -> Account {
        var copy = base
        change(&copy)
        return copy
    }

    @Test
    func labelOnlyChangeNeedsNothing() {
        let old = account()
        let new = edited(old) { $0.shortLabel = "B" }
        for (loaded, active) in [(true, true), (true, false), (false, false)] {
            #expect(
                AccountEditPolicy.plan(old: old, new: new, isLoaded: loaded, isActive: active)
                    == AccountEditPlan(clearsResumeURL: false, slot: .keep)
            )
        }
    }

    @Test
    func newStartAddressRecreatesAndClearsResumeURL() {
        let old = account()
        let new = edited(old) { $0.defaultURL = URL(string: "https://web.whatsapp.com/other")! }
        #expect(
            AccountEditPolicy.plan(old: old, new: new, isLoaded: true, isActive: true)
                == AccountEditPlan(clearsResumeURL: true, slot: .recreate)
        )
        #expect(
            AccountEditPolicy.plan(old: old, new: new, isLoaded: true, isActive: false)
                == AccountEditPlan(clearsResumeURL: true, slot: .recreate)
        )
        #expect(
            AccountEditPolicy.plan(old: old, new: new, isLoaded: false, isActive: false)
                == AccountEditPlan(clearsResumeURL: true, slot: .keep)
        )
    }

    @Test
    func newServiceRecreatesButKeepsResumeURL() {
        let old = account()
        let new = edited(old) { $0.recipeID = RecipeID.custom }
        #expect(
            AccountEditPolicy.plan(old: old, new: new, isLoaded: true, isActive: true)
                == AccountEditPlan(clearsResumeURL: false, slot: .recreate)
        )
    }

    @Test
    func backgroundTabSwitchedToScheduledUnloads() {
        let old = account(policy: .smartWarm)
        let new = edited(old) {
            $0.keepAlivePolicy = .scheduledCheck
            $0.defaultURL = URL(string: "https://web.whatsapp.com/other")!
        }
        #expect(
            AccountEditPolicy.plan(old: old, new: new, isLoaded: true, isActive: false)
                == AccountEditPlan(clearsResumeURL: true, slot: .unload)
        )
    }

    @Test
    func openTabSwitchedToScheduledStaysUntilLeft() {
        let old = account(policy: .smartWarm)
        let new = edited(old) { $0.keepAlivePolicy = .scheduledCheck }
        #expect(
            AccountEditPolicy.plan(old: old, new: new, isLoaded: true, isActive: true).slot == .keep
        )
    }

    @Test
    func sleepingAccountMadeAlwaysWarmLoads() {
        let old = account(policy: .scheduledCheck)
        let new = edited(old) { $0.keepAlivePolicy = .alwaysWarm }
        #expect(AccountEditPolicy.plan(old: old, new: new, isLoaded: false, isActive: false).slot == .load)
        let smart = edited(old) { $0.keepAlivePolicy = .smartWarm }
        #expect(AccountEditPolicy.plan(old: old, new: smart, isLoaded: false, isActive: false).slot == .keep)
    }
}
