import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    // MARK: - Staging park / content size

    /// Visible `WebViewContainer` reports the real content pane; debounced into the park.
    func reportContentSize(_ size: CGSize) {
        guard WebViewStagingPolicy.isUsableContentSize(size) else { return }
        if WebViewStagingPolicy.sizesApproximatelyEqual(reportedContentSize, size) {
            return
        }
        // Layout fires every frame — do not cancel/restart debounce for the same pending size.
        if WebViewStagingPolicy.isUsableContentSize(pendingReportedContentSize),
           WebViewStagingPolicy.sizesApproximatelyEqual(pendingReportedContentSize, size)
        {
            return
        }
        pendingReportedContentSize = size
        contentSizeDebounceTask?.cancel()
        let pending = size
        contentSizeDebounceTask = Task { @MainActor in
            try? await Task.sleep(
                nanoseconds: WebViewStagingPolicy.contentResizeDebounceNanoseconds
            )
            guard !Task.isCancelled else { return }
            self.pendingReportedContentSize = .zero
            self.applyReportedContentSize(pending)
        }
    }

    private func applyReportedContentSize(_ size: CGSize) {
        guard WebViewStagingPolicy.isUsableContentSize(size) else { return }
        if WebViewStagingPolicy.sizesApproximatelyEqual(reportedContentSize, size) {
            return
        }
        reportedContentSize = size
        stagingPark.ensureAttached(to: resolveMainWindow())
        stagingPark.updateContentSize(size)
        // Thin park layout may have skipped settle; retry once real content size lands.
        retryParkSettleForUnsettledSlots()
    }

    /// Retries settle for parked warms that never cleared the load/layout gate.
    private func retryParkSettleForUnsettledSlots() {
        for accountID in slots.keys where !parkSettledAccountIDs.contains(accountID) {
            settleParkedSlotIfNeeded(accountID: accountID)
        }
    }

    private func resolveMainWindow() -> NSWindow? {
        NSApp.keyWindow
            ?? NSApp.mainWindow
            ?? NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil })
    }

    /// Prefer host-reported size, then window−chrome estimate, then provisional fallback.
    func resolvedWebViewFrame() -> CGRect {
        if WebViewStagingPolicy.isUsableContentSize(reportedContentSize) {
            return CGRect(origin: .zero, size: reportedContentSize)
        }
        if let window = resolveMainWindow(), let contentView = window.contentView {
            let estimated = WebViewStagingPolicy.estimatedContentSize(
                windowContentSize: contentView.bounds.size,
                showDockTitles: PreferencesStore.shared.current.showDockTitles
            )
            if WebViewStagingPolicy.isUsableContentSize(estimated) {
                reportedContentSize = estimated
                stagingPark.ensureAttached(to: window)
                stagingPark.updateContentSize(estimated)
                return CGRect(origin: .zero, size: estimated)
            }
        }
        return Self.provisionalWebViewFrame
    }

    func parkSlotWebView(_ webView: WKWebView) {
        let frame = resolvedWebViewFrame()
        stagingPark.ensureAttached(to: resolveMainWindow())
        if !WebViewStagingPolicy.isUsableContentSize(stagingPark.contentSize) {
            stagingPark.updateContentSize(frame.size)
        }
        if let hosted = webView as? HostedWebView,
           let accountID = accountID(for: webView)
        {
            hosted.isFocusAllowed = FocusPolicy.allowsFocus(
                slotAccountID: accountID,
                activeAccountID: activeAccountID
            )
        }
        stagingPark.park(webView)
        applyFocusPolicy()
        // Leave / re-park with usable size: settle if load already ready and never settled.
        if let accountID = accountID(for: webView) {
            settleParkedSlotIfNeeded(accountID: accountID)
        }
    }

    func unparkSlotWebView(_ webView: WKWebView) {
        stagingPark.unpark(webView)
        applyFocusPolicy()
    }

    func applyFocusPolicy() {
        for (id, slot) in slots {
            guard let hosted = slot.webView as? HostedWebView else { continue }
            if let label = accountStore.account(id: id)?.shortLabel {
                hosted.debugLabel = label
            }
            hosted.isFocusAllowed = FocusPolicy.allowsFocus(
                slotAccountID: id,
                activeAccountID: activeAccountID
            )
        }
        reassertActiveFirstResponderIfNeeded()
    }

    private func reassertActiveFirstResponderIfNeeded() {
        guard let window = NSApp.keyWindow else { return }
        let activeView = activeAccountID.flatMap { slots[$0]?.webView }
        let parked = activeView.map { stagingPark.isParked($0) } ?? false
        let kind = firstResponderKind(in: window, activeWebView: activeView)
        guard FocusPolicy.shouldReassertFirstResponder(
            windowIsKey: window.isKeyWindow,
            hasActiveWebView: activeView != nil,
            activeWebViewIsParked: parked,
            firstResponder: kind
        ) else { return }
        window.makeFirstResponder(activeView)
    }

    private func firstResponderKind(
        in window: NSWindow,
        activeWebView: WKWebView?
    ) -> FocusPolicy.FirstResponderKind {
        guard let responder = window.firstResponder else { return .none }
        if responder === window { return .window }
        if let activeWebView, responderBelongs(responder, to: activeWebView) {
            return .activeWebView
        }
        for slot in slots.values where slot.webView !== activeWebView {
            if responderBelongs(responder, to: slot.webView) {
                return .otherWebView
            }
        }
        if responder is WKWebView {
            return .otherWebView
        }
        return .other
    }

    private func responderBelongs(_ responder: NSResponder, to webView: WKWebView) -> Bool {
        if responder === webView { return true }
        guard let view = responder as? NSView else { return false }
        return view.isDescendant(of: webView)
    }

    /// After usable load while parked: one layout nudge, then soft-freeze.
    /// Marks settled only when load + bounds + nudge are real — never on timeout/thin layout.
    func settleParkedSlotIfNeeded(accountID: UUID) {
        guard accountID != activeAccountID else { return }
        guard let slot = slots[accountID], !slot.isEphemeral else { return }
        guard stagingPark.isParked(slot.webView) else { return }

        let webView = slot.webView
        if parkSettledAccountIDs.contains(accountID) {
            suspendSlot(accountID: accountID)
            return
        }

        let loadReady = slot.loadState == .loaded || slot.isContentRevealReady
        let boundsSource = webView.superview?.bounds ?? webView.bounds
        let hasUsableBounds = boundsSource.width > 1 && boundsSource.height > 1

        if !WebViewLayoutNudge.wasPreviouslyNudged(webView), hasUsableBounds {
            if let superviewBounds = webView.superview?.bounds,
               superviewBounds.width > 1,
               superviewBounds.height > 1
            {
                webView.frame = superviewBounds
            }
            WebViewLayoutNudge.apply(to: webView)
        }
        // apply no-ops on tiny size and does not set the nudged flag — check after attempt.
        let nudgeSucceededOrPrior = WebViewLayoutNudge.wasPreviouslyNudged(webView)

        guard ParkSettlePolicy.mayMarkSettled(
            isParked: true,
            isActive: false,
            isEphemeral: false,
            loadReady: loadReady,
            hasUsableBounds: hasUsableBounds,
            nudgeSucceededOrPrior: nudgeSucceededOrPrior
        ) else { return }

        parkSettledAccountIDs.insert(accountID)
        Self.appendSharedDebugLog("park-settle \(accountID.uuidString)")
        // Capture gen at schedule time — select/resume bumps gen so this freeze is skipped.
        let scheduledGeneration = pageEnergyGeneration[accountID] ?? 0
        // Apply restores frame on the next main turn; freeze after that lands.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard self.activeAccountID != accountID else { return }
            guard self.slots[accountID]?.webView === webView else { return }
            guard PageEnergyPolicy.shouldRunPendingSettleFreeze(
                scheduledGeneration: scheduledGeneration,
                currentGeneration: self.pageEnergyGeneration[accountID] ?? 0
            ) else { return }
            self.suspendSlot(accountID: accountID)
        }
    }

    /// Lets queued park nudge restore + freeze run before callers soft-freeze again.
    func yieldMainTurn() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }
    }
}
