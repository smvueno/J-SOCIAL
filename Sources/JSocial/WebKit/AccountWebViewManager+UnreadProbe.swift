import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    /// Brief background wake for any account (startup warm / scheduled check).
    /// Does not steal the active tab. `purpose` decides whether a cold account stays loaded
    /// afterwards (`AccountKeepAlivePolicy.staysWarmAfterBackgroundCheck`).
    /// When `unreadCheckUsesStartURL`, may briefly visit inbox then restore Resume URL.
    /// Same-ID callers coalesce onto one in-flight check (no parallel create).
    @discardableResult
    func performBackgroundCheck(accountID: UUID, purpose: BackgroundCheckPurpose) async -> UnreadSnapshot? {
        if let existing = backgroundChecksInFlight[accountID] {
            return await existing.value
        }
        let task = Task { @MainActor in
            defer { self.backgroundChecksInFlight[accountID] = nil }
            return await self.executeBackgroundCheck(accountID: accountID, purpose: purpose)
        }
        backgroundChecksInFlight[accountID] = task
        return await task.value
    }

    private func executeBackgroundCheck(accountID: UUID, purpose: BackgroundCheckPurpose) async -> UnreadSnapshot? {
        guard let account = accountStore.account(id: accountID) else { return nil }

        if activeAccountID == accountID {
            let unread = await runProbe(account: account, followsFreshLoad: false)
            scheduledCheckCount += 1
            onUnreadProbed?(accountID, unread)
            return unread
        }

        unreadCheckNavigatingAccountIDs.insert(accountID)
        defer { unreadCheckNavigatingAccountIDs.remove(accountID) }

        let checkURL = Self.unreadCheckURL(for: account)
        let resumeURL = Self.preferredURL(for: account)

        if let slot = slots[accountID], !slot.isEphemeral {
            touchSlot(accountID: accountID)
            let pageBefore = slot.webView.url
            let ownsSlot = slotOwnership(accountID: accountID)
            let hopped = await navigateForUnreadCheckIfNeeded(
                accountID: accountID,
                checkURL: checkURL,
                from: pageBefore
            )
            let unread = await runProbe(account: account, followsFreshLoad: hopped)
            if hopped, ownsSlot() {
                await navigateSlot(accountID: accountID, to: pageBefore ?? resumeURL)
            }
            if activeAccountID != accountID {
                if let webView = slots[accountID]?.webView, !stagingPark.isParked(webView) {
                    parkSlotWebView(webView)
                }
                suspendSlot(accountID: accountID)
            }
            scheduledCheckCount += 1
            onUnreadProbed?(accountID, unread)
            return unread
        }

        let staysWarm = account.keepAlivePolicy.staysWarmAfterBackgroundCheck(purpose)
        if slots[accountID] == nil {
            createAndLoadSlot(
                for: account,
                ephemeral: !staysWarm,
                loadURL: checkURL
            )
            enforceCapacity(protecting: activeAccountID ?? accountID)
        }
        let checkWebView = slots[accountID]?.webView
        let ownsSlot = slotOwnership(accountID: accountID)

        _ = await waitForLoad(accountID: accountID, timeout: Self.scheduledCheckTimeout)
        if activeAccountID != accountID {
            settleParkedSlotIfNeeded(accountID: accountID)
            await yieldMainTurn()
            suspendSlot(accountID: accountID)
        }
        let unread = await runProbe(account: account, followsFreshLoad: true)

        if activeAccountID != accountID {
            if !staysWarm {
                // Don't persist check URL over Resume URL — tear down without overwrite.
                let slot = slots[accountID]
                if BackgroundCheckSlotPolicy.removesCheckSlot(
                    isSameWebView: checkWebView != nil && slot?.webView === checkWebView,
                    isEphemeral: slot?.isEphemeral ?? false
                ) {
                    removeSlot(accountID: accountID)
                }
            } else if ownsSlot() {
                if var slot = slots[accountID] {
                    slot.isEphemeral = false
                    slots[accountID] = slot
                }
                // Ensure keep-warm slots are in the staging park (ephemeral creates skipped park).
                if let webView = slots[accountID]?.webView {
                    parkSlotWebView(webView)
                }
                // Park warm slot on Resume URL so switching back lands on the open chat.
                if checkURL.absoluteString != resumeURL.absoluteString {
                    parkSettledAccountIDs.remove(accountID)
                    await navigateSlot(accountID: accountID, to: resumeURL)
                    if ownsSlot() {
                        settleParkedSlotIfNeeded(accountID: accountID)
                        await yieldMainTurn()
                    }
                }
                // Keep unread alive but stop compositor/animation burn while detached.
                if ownsSlot() {
                    suspendSlot(accountID: accountID)
                }
                enforceCapacity(protecting: activeAccountID ?? accountID)
            }
        }
        scheduledCheckCount += 1
        onUnreadProbed?(accountID, unread)
        return unread
    }

    /// Snapshot of the slot as a check starts; the returned check says whether the check may still
    /// act on it (`BackgroundCheckSlotPolicy.ownsSlotAfterCheck`).
    private func slotOwnership(accountID: UUID) -> () -> Bool {
        let webView = slots[accountID]?.webView
        let idleSinceAtStart = slots[accountID]?.idleSince
        return { [weak self] in
            guard let self else { return false }
            let slot = self.slots[accountID]
            return BackgroundCheckSlotPolicy.ownsSlotAfterCheck(
                isSameWebView: webView != nil && slot?.webView === webView,
                isActive: self.activeAccountID == accountID,
                idleSinceAtStart: idleSinceAtStart,
                idleSinceNow: slot?.idleSince
            )
        }
    }

    /// Navigate to inbox for unread scrape when current page differs; returns whether we hopped.
    private func navigateForUnreadCheckIfNeeded(
        accountID: UUID,
        checkURL: URL,
        from current: URL?
    ) async -> Bool {
        guard let current else {
            await navigateSlot(accountID: accountID, to: checkURL)
            return true
        }
        guard current.absoluteString != checkURL.absoluteString else { return false }
        await navigateSlot(accountID: accountID, to: checkURL)
        return true
    }

    private func navigateSlot(accountID: UUID, to url: URL) async {
        guard let webView = slots[accountID]?.webView else { return }
        if var slot = slots[accountID] {
            slot.loadState = .loading
            slots[accountID] = slot
        }
        webView.load(URLRequest(url: url))
        _ = await waitForLoad(accountID: accountID, timeout: Self.scheduledCheckTimeout)
    }

    private func waitForLoad(accountID: UUID, timeout: Duration) async -> AccountLoadState {
        if let slot = slots[accountID] {
            switch slot.loadState {
            case .loaded, .failed:
                return slot.loadState
            default:
                break
            }
        } else {
            return .unloaded
        }

        return await withCheckedContinuation { (continuation: CheckedContinuation<AccountLoadState, Never>) in
            if let existing = loadContinuations.removeValue(forKey: accountID) {
                existing.resume(returning: .unloaded)
            }
            loadContinuations[accountID] = continuation
            let token = UUID()
            loadWaitTokens[accountID] = token
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                guard loadWaitTokens[accountID] == token else { return }
                loadWaitTokens.removeValue(forKey: accountID)
                if let pending = loadContinuations.removeValue(forKey: accountID) {
                    pending.resume(returning: slots[accountID]?.loadState ?? .unloaded)
                }
            }
        }
    }

    /// Extra wait until recipe `__jsocialReady` is true (avoids false zero on SPA boot).
    private func waitUntilProbeReady(account: Account, followsFreshLoad: Bool) async {
        guard let wait = ProbeReadyPolicy.readyWait(
            recipeHasOwnUnreadScript: RecipeCatalog.shared.hasOwnUnreadScript(forRecipeID: account.recipeID),
            followsFreshLoad: followsFreshLoad
        ) else { return }
        guard let webView = slots[account.id]?.webView else { return }
        let deadline = ContinuousClock.now + wait
        while ContinuousClock.now < deadline {
            guard slots[account.id]?.webView === webView else { return }
            let titleAny = try? await webView.evaluateJavaScript(
                "(document.title||'').trim()"
            )
            let title = (titleAny as? String) ?? ""
            if title.isEmpty {
                try? await Task.sleep(for: .milliseconds(400))
                continue
            }
            let ready = (try? await webView.evaluateJavaScript(ProbeReadyPolicy.evaluateJS)) as? Bool ?? false
            if ready { return }
            try? await Task.sleep(for: .milliseconds(400))
        }
    }

    private func runProbe(account: Account, followsFreshLoad: Bool) async -> UnreadSnapshot? {
        guard let webView = slots[account.id]?.webView else { return nil }
        await waitUntilProbeReady(account: account, followsFreshLoad: followsFreshLoad)
        // Probe in place — never navigate away from the user's current page/chat.
        let titleAny = try? await webView.evaluateJavaScript("document.title")
        let title = (titleAny as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // Empty title → page not started; recipe `__jsocialReady` / probe null handle SPA boot.
        if title.isEmpty {
            Self.appendUnreadDebugLog(
                account: account.shortLabel,
                recipeID: account.recipeID,
                count: nil,
                senderPresent: false,
                titleLen: 0,
                previewLen: nil
            )
            Self.appendSharedDebugLog("probe skip-empty-title \(account.shortLabel)\t\(account.recipeID)")
            return nil
        }
        let result = await unreadProbe.probeUnread(account: account, webView: webView)
        Self.appendUnreadDebugLog(
            account: account.shortLabel,
            recipeID: account.recipeID,
            count: result?.count,
            senderPresent: result?.sender != nil,
            titleLen: title.count,
            previewLen: result?.preview?.count
        )
        if let key = result?.activityKey {
            Self.appendSharedDebugLog(
                "activity \(account.shortLabel)\t\(account.recipeID)\tlines=\(key.split(separator: "\n", omittingEmptySubsequences: false).count)"
            )
        }
        return result
    }

    private static func appendUnreadDebugLog(
        account: String,
        recipeID: String,
        count: Int?,
        senderPresent: Bool,
        titleLen: Int,
        previewLen: Int?
    ) {
        // Only when running the shipped app bundle (not unit tests / swiftpm helper).
        guard Bundle.main.bundlePath.contains("J-SOCIAL.app") else { return }
        let previewPart = previewLen.map { "previewChars=\($0)" } ?? "previewChars=-"
        appendSharedDebugLog(
            "\(account)\t\(recipeID)\tcount=\(count.map(String.init) ?? "nil")\tsender=\(senderPresent ? "yes" : "no")\ttitleChars=\(titleLen)\t\(previewPart)"
        )
    }

    /// Shared Application Support debug line (probes + notifications).
    static func appendSharedDebugLog(_ message: String) {
        guard Bundle.main.bundlePath.contains("J-SOCIAL.app") else { return }
        SharedDebugLogWriter.shared.append(message)
    }

    /// Public probe for a live slot. `followsFreshLoad`: the page just finished loading (SPA may still boot).
    @discardableResult
    func probeLoadedAccount(_ accountID: UUID, followsFreshLoad: Bool) async -> UnreadSnapshot? {
        guard let account = accountStore.account(id: accountID),
              slots[accountID] != nil
        else { return nil }
        let unread = await runProbe(account: account, followsFreshLoad: followsFreshLoad)
        onUnreadProbed?(accountID, unread)
        return unread
    }
}
