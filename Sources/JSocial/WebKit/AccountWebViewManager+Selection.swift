import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    func select(accountID: UUID) {
        guard let account = accountStore.account(id: accountID) else { return }
        defer { applyFocusPolicy() }

        if activeAccountID == accountID, slots[accountID] != nil {
            touchSlot(accountID: accountID)
            if let slot = slots[accountID],
               DeadWebViewHeuristics.looksUnusable(url: slot.webView.url) {
                recoverDeadSlot(accountID: accountID, reason: "blank-on-reselect")
            } else {
                syncActiveLoadState()
            }
            return
        }

        if let previousID = activeAccountID, previousID != accountID {
            applyLeavePolicy(for: previousID)
        }

        activeAccountID = accountID
        lastErrorMessage = nil
        ephemeralAccountIDs.remove(accountID)
        if var slot = slots[accountID] {
            slot.isEphemeral = false
            slots[accountID] = slot
        }

        if let slot = slots[accountID] {
            touchSlot(accountID: accountID)
            if DeadWebViewHeuristics.looksUnusable(url: slot.webView.url) {
                freezeLastURLAccountIDs.remove(accountID)
                recoverDeadSlot(accountID: accountID, reason: "blank-on-select")
            } else {
                // Cancel in-flight leave-to-list before resume. A late list didCommit after
                // freeze is cleared must not overwrite thread lastURL (quick warm reselect race).
                slot.webView.stopLoading()
                unparkSlotWebView(slot.webView)
                restoreLeaveVisibilityIfNeeded(accountID: accountID)
                restoreLeaveStayIfNeeded(accountID: accountID)
                resumeSlot(accountID: accountID)
                restoreOpenConversationIfNeeded(accountID: accountID)
                // Clear freeze after restore so it still covers the restore navigation window.
                freezeLastURLAccountIDs.remove(accountID)
                syncActiveLoadState()
            }
            enforceCapacity(protecting: accountID)
            return
        }

        loadState = .loading
        isContentRevealReady = false
        createAndLoadSlot(for: account, ephemeral: false)
        enforceCapacity(protecting: accountID)
    }


    /// User Reload: clear recover-storm window and recreate the slot.
    /// After WebContent death, `WKWebView.reload()` is a no-op on a dead shell —
    /// recreate is required (JS/RAM spins can leave a white tab with a live URL).
    func reload() {
        guard let activeAccountID else { return }
        recentWebContentRecoverTimes[activeAccountID] = []
        guard accountStore.account(id: activeAccountID) != nil else { return }
        recoverDeadSlot(accountID: activeAccountID, reason: "user-reload")
    }

    func goBack() {
        guard let activeAccountID, let slot = slots[activeAccountID], slot.webView.canGoBack else { return }
        slot.webView.goBack()
    }

    /// Clears persisted `lastURL`, destroys the current web view, and loads `defaultURL`.
    /// Recreates the web view so SPA hash routes (e.g. Gmail settings) actually reset.
    func resetToStartPage(for accountID: UUID) {
        guard var account = accountStore.account(id: accountID) else { return }

        AccountWebViewManager.appendSharedDebugLog(
            "reset-home \(account.shortLabel)\t\(account.recipeID)\t\(account.defaultURL.absoluteString)"
        )

        account.lastURL = nil
        try? accountStore.update(account)

        if let previousID = activeAccountID, previousID != accountID {
            applyLeavePolicy(for: previousID)
        }

        activeAccountID = accountID
        lastErrorMessage = nil
        loadState = .loading
        isContentRevealReady = false
        ephemeralAccountIDs.remove(accountID)
        removeSlot(accountID: accountID)

        guard let freshAccount = accountStore.account(id: accountID) else { return }
        createAndLoadSlot(for: freshAccount, ephemeral: false, ignoreCache: true)
        enforceCapacity(protecting: accountID)
    }

    func clearCurrentView() {
        guard let activeAccountID else { return }
        persistURL(for: activeAccountID)
        navigationObservations.forEach { $0.invalidate() }
        navigationObservations = []
        removeSlot(accountID: activeAccountID)
        self.activeAccountID = nil
        loadState = .unloaded
        isContentRevealReady = false
        lastErrorMessage = nil
        if canGoBack { canGoBack = false }
    }

    func removeAccount(_ accountID: UUID) {
        if activeAccountID == accountID {
            activeAccountID = nil
            loadState = .unloaded
            isContentRevealReady = false
            lastErrorMessage = nil
            rebindNavigationObservations()
        }
        removeSlot(accountID: accountID)
    }

    func retry() {
        guard let activeAccountID else { return }
        let id = activeAccountID
        // Clear storm window so Retry after recover-suppressed can recreate.
        recentWebContentRecoverTimes[id] = []
        removeSlot(accountID: id)
        self.activeAccountID = nil
        select(accountID: id)
    }

    nonisolated static func preferredURL(for account: Account) -> URL {
        if let lastURL = account.lastURL, isPersistable(lastURL, recipeID: account.recipeID) {
            return lastURL
        }
        return account.defaultURL
    }

    /// Background unread check URL. Default: start/inbox (`unreadCheckUsesStartURL`).
    /// Resume URL (`preferredURL`) stays separate for when the user opens the account.
    nonisolated static func unreadCheckURL(
        for account: Account,
        catalog: RecipeCatalog = .shared
    ) -> URL {
        let recipe = catalog.recipe(id: account.recipeID)
        if recipe.unreadCheckUsesStartURL {
            return account.defaultURL
        }
        return preferredURL(for: account)
    }

    /// Rejects non-http(s) and recipe `rejectHostSuffixes` (e.g. Gmail marketing dead-ends).
    nonisolated static func isPersistable(
        _ url: URL,
        recipeID: String? = nil,
        catalog: RecipeCatalog = .shared
    ) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return false
        }
        guard let host = url.host?.lowercased() else { return false }
        if let recipeID, catalog.rejectsHost(host, forRecipeID: recipeID) {
            return false
        }
        return true
    }

    func persistURL(for accountID: UUID) {
        guard !freezeLastURLAccountIDs.contains(accountID) else { return }
        guard !(unreadCheckNavigatingAccountIDs.contains(accountID) && activeAccountID != accountID) else { return }
        guard var account = accountStore.account(id: accountID),
              let slot = slots[accountID],
              let url = Self.bestPersistableURL(for: slot.webView, recipeID: account.recipeID)
        else { return }

        let recipe = RecipeCatalog.shared.recipe(id: account.recipeID)
        // Always — including when active. Thread lastURL must never be overwritten by a
        // non-conversation (list) URL (e.g. late leave-to-list commit after warm reselect).
        if LeaveOpenConversationPolicy.shouldKeepExistingLastURL(
            proposing: url,
            existingLastURL: account.lastURL,
            config: recipe.leaveOpenConversation
        ) {
            return
        }

        account.lastURL = url
        try? accountStore.update(account)
    }

    static func bestPersistableURL(for webView: WKWebView, recipeID: String? = nil) -> URL? {
        if let url = webView.url, isPersistable(url, recipeID: recipeID) { return url }
        if let url = webView.backForwardList.currentItem?.url, isPersistable(url, recipeID: recipeID) {
            return url
        }
        return nil
    }
}
