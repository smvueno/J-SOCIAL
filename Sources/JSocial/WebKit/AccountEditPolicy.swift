import Foundation

/// What an open page needs after the user saves an account edit.
struct AccountEditPlan: Equatable {
    enum SlotChange: Equatable {
        case keep
        /// New page with the new address, service scripts and user agent.
        case recreate
        case unload
        /// Load in the background (the account became Always warm).
        case load
    }

    /// The start address changed: the saved Resume URL belongs to the old one.
    var clearsResumeURL: Bool
    var slot: SlotChange
}

enum AccountEditPolicy {
    static func plan(old: Account, new: Account, isLoaded: Bool, isActive: Bool) -> AccountEditPlan {
        let addressChanged = old.defaultURL.absoluteString != new.defaultURL.absoluteString
        let pageChanged = addressChanged || old.recipeID != new.recipeID
        let slot: AccountEditPlan.SlotChange
        if !isLoaded {
            let becameAlwaysWarm = old.keepAlivePolicy != .alwaysWarm && new.keepAlivePolicy == .alwaysWarm
            slot = becameAlwaysWarm ? .load : .keep
        } else if !isActive, new.keepAlivePolicy == .scheduledCheck {
            slot = .unload
        } else {
            slot = pageChanged ? .recreate : .keep
        }
        return AccountEditPlan(clearsResumeURL: addressChanged, slot: slot)
    }
}
