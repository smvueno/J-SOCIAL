import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    func syncActiveLoadState() {
        guard let activeAccountID, let slot = slots[activeAccountID] else {
            loadState = .unloaded
            isContentRevealReady = false
            rebindNavigationObservations()
            return
        }
        loadState = slot.loadState
        // Warm resume: already-loaded (or previously revealed) pages show instantly.
        if slot.isContentRevealReady || slot.loadState == .loaded {
            if !slot.isContentRevealReady {
                var ready = slot
                ready.isContentRevealReady = true
                slots[activeAccountID] = ready
            }
            isContentRevealReady = true
        } else {
            isContentRevealReady = false
        }
        rebindNavigationObservations()
    }

    func cancelContentReveal(for accountID: UUID) {
        contentRevealTasks.removeValue(forKey: accountID)?.cancel()
    }

    func markContentRevealReady(for accountID: UUID) {
        guard var slot = slots[accountID] else { return }
        if !slot.isContentRevealReady {
            slot.isContentRevealReady = true
            slots[accountID] = slot
        }
        if accountID == activeAccountID {
            isContentRevealReady = true
        }
        // Parked warm slots: nudge once at content size, then soft-freeze.
        settleParkedSlotIfNeeded(accountID: accountID)
    }

    func scheduleContentReveal(for accountID: UUID, url: URL?) {
        guard ContentRevealPolicy.shouldReveal(
            url: url,
            alreadyReady: slots[accountID]?.isContentRevealReady == true
        ) else { return }

        cancelContentReveal(for: accountID)
        contentRevealTasks[accountID] = Task { @MainActor in
            try? await Task.sleep(for: ContentRevealPolicy.minimumCoverDelay)
            guard !Task.isCancelled else { return }
            guard let slot = slots[accountID] else { return }
            guard ContentRevealPolicy.shouldReveal(
                url: slot.webView.url,
                alreadyReady: slot.isContentRevealReady
            ) else { return }
            markContentRevealReady(for: accountID)
            contentRevealTasks[accountID] = nil
        }
    }

    /// Tracks `canGoBack` / `url` via KVO — needed because chat SPAs use `history.pushState`
    /// without triggering WKNavigationDelegate.
    func rebindNavigationObservations() {
        navigationObservations.forEach { $0.invalidate() }
        navigationObservations = []

        guard let view = webView else {
            if canGoBack { canGoBack = false }
            return
        }

        let apply: @Sendable (WKWebView) -> Void = { [weak self] observed in
            Task { @MainActor [weak self] in
                guard let self, observed === self.webView else { return }
                let next = observed.canGoBack
                if self.canGoBack != next { self.canGoBack = next }
            }
        }

        navigationObservations = [
            view.observe(\.canGoBack, options: [.initial, .new]) { observed, _ in apply(observed) },
            view.observe(\.url, options: [.new]) { observed, _ in apply(observed) },
        ]
    }

    func updateSlotLoadState(for webView: WKWebView, state: AccountLoadState) {
        guard let accountID = accountID(for: webView) else { return }
        var slot = slots[accountID]!
        slot.loadState = state
        slots[accountID] = slot
        if accountID == activeAccountID {
            loadState = state
        }
        switch state {
        case .loaded, .failed, .unloaded:
            loadWaitTokens.removeValue(forKey: accountID)
            if let continuation = loadContinuations.removeValue(forKey: accountID) {
                continuation.resume(returning: state)
            }
        case .loading:
            break
        }
    }
}
