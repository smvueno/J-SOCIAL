import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    /// Recipe leave mode: visibility fake, stay (Read suppress), navigate-to-list, or none.
    func applyLeaveOpenConversation(accountID: UUID) {
        guard let account = accountStore.account(id: accountID),
              let webView = slots[accountID]?.webView
        else { return }

        let recipe = RecipeCatalog.shared.recipe(id: account.recipeID)
        let config = recipe.leaveOpenConversation
        switch LeaveOpenConversationPolicy.resolvedMode(config) {
        case .visibility:
            applyLeaveVisibilityHidden(webView: webView, account: account)
        case .stay:
            applyLeaveStayAway(webView: webView, account: account)
        case .navigateToList:
            navigateToListIfLeavingOpenConversation(
                accountID: accountID,
                account: account,
                webView: webView,
                config: config
            )
        case LeaveOpenConversationMode.none:
            break
        }
    }

    private func applyLeaveVisibilityHidden(
        webView: WKWebView,
        account: Account
    ) {
        webView.evaluateJavaScript(LeaveVisibilityScript.hiddenJS) { _, _ in }
        AccountWebViewManager.appendSharedDebugLog(
            "leave-visibility-hidden \(account.shortLabel)\t\(account.recipeID)"
        )
    }

    /// Stay on open DM; recipe leave.js suppresses mark-seen while away.
    private func applyLeaveStayAway(
        webView: WKWebView,
        account: Account
    ) {
        webView.evaluateJavaScript(LeaveVisibilityScript.stayAwayJS) { _, _ in }
        AccountWebViewManager.appendSharedDebugLog(
            "leave-stay-away \(account.shortLabel)\t\(account.recipeID)"
        )
    }

    /// Warm reselect: clear forced Page Visibility before thaw.
    func restoreLeaveVisibilityIfNeeded(accountID: UUID) {
        guard let account = accountStore.account(id: accountID),
              let webView = slots[accountID]?.webView
        else { return }
        let recipe = RecipeCatalog.shared.recipe(id: account.recipeID)
        guard LeaveOpenConversationPolicy.resolvedMode(recipe.leaveOpenConversation) == .visibility
        else { return }

        webView.evaluateJavaScript(LeaveVisibilityScript.shownJS) { _, _ in }
        AccountWebViewManager.appendSharedDebugLog(
            "leave-visibility-shown \(account.shortLabel)\t\(account.recipeID)"
        )
    }

    /// Warm reselect: clear stay-away mark-seen suppress before thaw.
    func restoreLeaveStayIfNeeded(accountID: UUID) {
        guard let account = accountStore.account(id: accountID),
              let webView = slots[accountID]?.webView
        else { return }
        let recipe = RecipeCatalog.shared.recipe(id: account.recipeID)
        guard LeaveOpenConversationPolicy.resolvedMode(recipe.leaveOpenConversation) == .stay
        else { return }

        webView.evaluateJavaScript(LeaveVisibilityScript.stayRestoreJS) { _, _ in }
        AccountWebViewManager.appendSharedDebugLog(
            "leave-stay-restore \(account.shortLabel)\t\(account.recipeID)"
        )
    }

    /// Leave open chat → list/inbox so warm probes see list DOM. Resume URL stays the thread.
    private func navigateToListIfLeavingOpenConversation(
        accountID: UUID,
        account: Account,
        webView: WKWebView,
        config: LeaveOpenConversationConfig?
    ) {
        let current = Self.bestPersistableURL(for: webView, recipeID: account.recipeID)
            ?? webView.url
        guard let listURL = LeaveOpenConversationPolicy.listURLIfNeeded(
            current: current,
            config: config,
            accountDefault: account.defaultURL
        ) else { return }

        freezeLastURLAccountIDs.insert(accountID)
        let style = config?.navigateStyle ?? .load
        if style == .soft {
            softNavigate(
                accountID: accountID,
                webView: webView,
                url: listURL,
                purpose: .leaveToList,
                account: account,
                config: config
            )
        } else {
            webView.load(URLRequest(url: listURL))
            AccountWebViewManager.appendSharedDebugLog(
                "leave-to-list \(account.shortLabel)\t\(account.recipeID)\t\(listURL.absoluteString)"
            )
        }
    }

    private enum SoftNavigatePurpose {
        case leaveToList
        case restoreThread
    }

    /// Prefer `location.assign`; fall back to `load` if still off-target after a short wait.
    /// Fallback is gated so a quick warm reselect cancels it (race with leave-to-list).
    private func softNavigate(
        accountID: UUID,
        webView: WKWebView,
        url: URL,
        purpose: SoftNavigatePurpose,
        account: Account,
        config: LeaveOpenConversationConfig?
    ) {
        let tag: String
        let js: String
        switch purpose {
        case .leaveToList:
            tag = "leave-to-list-soft"
            // Recipe `leave.js` may SPA-click back/inbox (IG); else location.assign.
            js = LeaveVisibilityScript.leaveOpenConversationJS(
                leaveScriptSource: RecipeCatalog.shared.leaveScriptSource(
                    forRecipeID: account.recipeID
                ),
                listURL: url
            )
        case .restoreThread:
            tag = "restore-open-conversation-soft"
            js = LeaveVisibilityScript.softAssignJS(url: url)
        }
        AccountWebViewManager.appendSharedDebugLog(
            "\(tag) \(account.shortLabel)\t\(account.recipeID)\t\(url.absoluteString)"
        )
        webView.evaluateJavaScript(js) { result, _ in
            guard purpose == .leaveToList,
                  let raw = result as? String, !raw.isEmpty
            else { return }
            AccountWebViewManager.appendSharedDebugLog(
                "leave-to-list-soft-result \(account.shortLabel)\t\(account.recipeID)\t\(raw)"
            )
        }

        let fallbackDelay: TimeInterval = 0.45
        DispatchQueue.main.asyncAfter(deadline: .now() + fallbackDelay) { [weak self] in
            guard let self else { return }
            self.softNavigateFallbackIfNeeded(
                accountID: accountID,
                url: url,
                purpose: purpose,
                accountLabel: account.shortLabel,
                recipeID: account.recipeID,
                config: config
            )
        }
    }

    private func softNavigateFallbackIfNeeded(
        accountID: UUID,
        url: URL,
        purpose: SoftNavigatePurpose,
        accountLabel: String,
        recipeID: String,
        config: LeaveOpenConversationConfig?
    ) {
        guard let webView = slots[accountID]?.webView else { return }
        let current = webView.url

        switch purpose {
        case .leaveToList:
            // Still leaving: not active, freeze still held, page still looks like a thread.
            guard activeAccountID != accountID,
                  freezeLastURLAccountIDs.contains(accountID)
            else { return }
            if LeaveOpenConversationPolicy.softLeaveReachedList(current: current, config: config) {
                return
            }
            webView.load(URLRequest(url: url))
            AccountWebViewManager.appendSharedDebugLog(
                "leave-to-list-soft-fallback \(accountLabel)\t\(recipeID)\t\(url.absoluteString)"
            )
        case .restoreThread:
            // Still restoring: still active, freeze still held until restore window ends.
            guard activeAccountID == accountID else { return }
            if LeaveOpenConversationPolicy.softRestoreReachedThread(
                current: current,
                target: url,
                pathContainsAny: config?.pathContainsAny ?? []
            ) {
                return
            }
            webView.load(URLRequest(url: url))
            AccountWebViewManager.appendSharedDebugLog(
                "restore-open-conversation-soft-fallback \(accountLabel)\t\(recipeID)\t\(url.absoluteString)"
            )
        }
    }

    /// Warm reselect: reopen persisted thread after leave-to-list parked on inbox.
    func restoreOpenConversationIfNeeded(accountID: UUID) {
        guard let account = accountStore.account(id: accountID),
              let slot = slots[accountID],
              let lastURL = account.lastURL,
              Self.isPersistable(lastURL, recipeID: account.recipeID)
        else { return }

        let recipe = RecipeCatalog.shared.recipe(id: account.recipeID)
        let config = recipe.leaveOpenConversation
        let current = slot.webView.url
        guard LeaveOpenConversationPolicy.shouldRestore(
            lastURL: lastURL,
            currentURL: current,
            config: config
        ) else { return }

        let style = config?.navigateStyle ?? .load
        // Soft SPA restore keeps the painted page — do not flash the loading cover.
        // Hard `load` still hides until didCommit/didFinish reveal.
        if style != .soft, var updating = slots[accountID] {
            updating.loadState = .loading
            updating.isContentRevealReady = false
            slots[accountID] = updating
        }

        if style == .soft {
            softNavigate(
                accountID: accountID,
                webView: slot.webView,
                url: lastURL,
                purpose: .restoreThread,
                account: account,
                config: config
            )
        } else {
            AccountWebViewManager.appendSharedDebugLog(
                "restore-open-conversation \(account.shortLabel)\t\(account.recipeID)\t\(lastURL.absoluteString)"
            )
            slot.webView.load(URLRequest(url: lastURL))
        }
    }
}
