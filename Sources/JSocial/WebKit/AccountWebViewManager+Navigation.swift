import AppKit
import Foundation
import WebKit

extension AccountWebViewManager: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        let kind = ExternalLinkPolicy.navigationKind(for: navigationAction)
        let isNewWindow = navigationAction.targetFrame == nil
        let targetsSubframe = navigationAction.targetFrame.map { !$0.isMainFrame } ?? false
        let decision = ExternalLinkPolicy.decision(
            for: url,
            account: account(for: webView),
            isNewWindow: isNewWindow,
            navigationType: kind,
            targetsSubframe: targetsSubframe,
            isUserInitiated: ExternalLinkPolicy.isUserInitiated(navigationAction)
        )

        switch decision {
        case .openExternally:
            Self.appendSharedDebugLog("external-open \(url.host ?? "?")\t\(url.scheme ?? "")")
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
        case .allowInApp:
            decisionHandler(.allow)
        case .cancel:
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        updateSlotLoadState(for: webView, state: .loading)
        if webView === self.webView {
            lastErrorMessage = nil
        }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if let accountID = accountID(for: webView) {
            persistURL(for: accountID)
            scheduleContentReveal(for: accountID, url: webView.url)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Settle parked warms before resuming waitForLoad so nudge runs before freeze callers.
        if let accountID = accountID(for: webView) {
            persistURL(for: accountID)
            // Fallback if didCommit never saw a usable URL (or delay still pending).
            markContentRevealReady(for: accountID)
            cancelContentReveal(for: accountID)
            if !unreadCheckNavigatingAccountIDs.contains(accountID) {
                Task { @MainActor in
                    _ = await self.probeLoadedAccount(accountID)
                }
            }
        }
        updateSlotLoadState(for: webView, state: .loaded)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationFailure(webView: webView, error: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationFailure(webView: webView, error: error)
    }

    private func handleNavigationFailure(webView: WKWebView, error: Error) {
        if NavigationFailurePolicy.isBenignInterruption(error) {
            return
        }
        let message = error.localizedDescription
        updateSlotLoadState(for: webView, state: .failed(message: message))
        if let accountID = accountID(for: webView) {
            cancelContentReveal(for: accountID)
            // Keep webview opacity 0; failed overlay owns the surface.
            if var slot = slots[accountID] {
                slot.isContentRevealReady = false
                slots[accountID] = slot
            }
            if accountID == activeAccountID {
                isContentRevealReady = false
            }
        }
        if webView === self.webView {
            lastErrorMessage = message
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard let accountID = accountID(for: webView) else {
            return
        }
        recoverDeadSlot(accountID: accountID, reason: "process-terminated")
    }
}
