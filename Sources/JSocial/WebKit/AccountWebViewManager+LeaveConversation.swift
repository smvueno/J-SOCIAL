import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    /// Recipe leave mode: visibility fake, stay (Read suppress), or none.
    func applyLeaveOpenConversation(accountID: UUID) {
        guard let account = accountStore.account(id: accountID),
              let webView = slots[accountID]?.webView
        else { return }

        let recipe = RecipeCatalog.shared.recipe(id: account.recipeID)
        switch LeaveOpenConversationPolicy.resolvedMode(recipe.leaveOpenConversation) {
        case .visibility:
            applyLeaveVisibilityHidden(webView: webView, account: account)
        case .stay:
            applyLeaveStayAway(webView: webView, account: account)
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
}
