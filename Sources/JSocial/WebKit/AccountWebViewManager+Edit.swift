import Foundation

extension AccountWebViewManager {
    /// Brings an account's page in line with an edit already saved to the store.
    func applyAccountEdit(from old: Account, to new: Account) {
        let id = new.id
        let isActive = activeAccountID == id
        let plan = AccountEditPolicy.plan(
            old: old,
            new: new,
            isLoaded: slots[id] != nil,
            isActive: isActive
        )
        if !plan.clearsResumeURL, plan.slot == .recreate || plan.slot == .unload {
            persistURL(for: id)
        }
        if plan.clearsResumeURL, var saved = accountStore.account(id: id), saved.lastURL != nil {
            saved.lastURL = nil
            try? accountStore.update(saved)
        }
        if plan.clearsResumeURL {
            savedPageHistory[id] = nil
        }
        switch plan.slot {
        case .keep:
            break
        case .unload:
            removeSlot(accountID: id)
        case .load:
            ensureWarm(accountID: id)
        case .recreate:
            guard let account = accountStore.account(id: id) else { return }
            AccountWebViewManager.appendSharedDebugLog(
                "edit-recreate \(account.shortLabel)\t\(account.recipeID)"
            )
            if isActive {
                loadState = .loading
                isContentRevealReady = false
            }
            createAndLoadSlot(for: account, ephemeral: false)
            enforceCapacity(protecting: activeAccountID ?? id)
        }
    }
}
