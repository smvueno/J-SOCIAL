import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    /// Tear down a dead WKWebView shell and load again from the account’s preferred URL.
    /// Prefer recreate over `reload()` — after content-process death the view is unusable.
    /// Rapid repeats (e.g. Meta JS/RAM storm → kill → reload → storm) are suppressed.
    func recoverDeadSlot(accountID: UUID, reason: String) {
        guard let account = accountStore.account(id: accountID) else { return }
        let now = Date()
        var recent = WebContentRecoverPolicy.prunedTimes(
            recentWebContentRecoverTimes[accountID] ?? []
        )
        if !WebContentRecoverPolicy.shouldRecreate(recentRecoverTimes: recent, now: now) {
            AccountWebViewManager.appendSharedDebugLog(
                "webcontent-recover-suppressed \(account.shortLabel)\t\(account.recipeID)\t\(reason)"
            )
            persistURL(for: accountID)
            removeSlot(accountID: accountID)
            let message = "This page keeps crashing. Open another account, then try this one again in a couple of minutes."
            if accountID == activeAccountID {
                loadState = .failed(message: message)
                isContentRevealReady = true
            }
            return
        }
        recent.append(now)
        recentWebContentRecoverTimes[accountID] = recent
        let ephemeral = slots[accountID]?.isEphemeral ?? false
        AccountWebViewManager.appendSharedDebugLog(
            "webcontent-recover \(account.shortLabel)\t\(account.recipeID)\t\(reason)"
        )
        persistURL(for: accountID)
        if accountID == activeAccountID {
            loadState = .loading
            isContentRevealReady = false
        }
        createAndLoadSlot(
            for: account,
            ephemeral: ephemeral,
            ignoreCache: true,
            loadURL: Self.preferredURL(for: account)
        )
    }

    /// Ensure always/smart accounts have a live slot without waiting on unread probe.
    /// Used at startup so pins turn warm (blue) immediately.
    @discardableResult
    func ensureWarm(accountID: UUID) -> Bool {
        guard let account = accountStore.account(id: accountID) else { return false }
        let keepWarm = account.keepAlivePolicy == .alwaysWarm
            || account.keepAlivePolicy == .smartWarm
        guard keepWarm else { return false }
        if slots[accountID] != nil { return true }
        createAndLoadSlot(
            for: account,
            ephemeral: false,
            loadURL: Self.preferredURL(for: account)
        )
        enforceCapacity(protecting: activeAccountID ?? accountID)
        return slots[accountID] != nil
    }

    func createAndLoadSlot(
        for account: Account,
        ephemeral: Bool,
        ignoreCache: Bool = false,
        loadURL: URL? = nil
    ) {
        // Replace must tear down first — otherwise prior WKWebView is orphaned.
        if slots[account.id] != nil {
            removeSlot(accountID: account.id)
        }

        let recipe = RecipeCatalog.shared.recipe(id: account.recipeID)
        let configuration = makeConfiguration(for: recipe)
        configuration.websiteDataStore = profileStore.dataStore(for: account.profileID)

        parkSettledAccountIDs.remove(account.id)
        let view = HostedWebView(frame: resolvedWebViewFrame(), configuration: configuration)
        view.debugLabel = account.shortLabel
        view.isFocusAllowed = FocusPolicy.allowsFocus(
            slotAccountID: account.id,
            activeAccountID: activeAccountID
        )
        view.customUserAgent = WebUserAgent.forRecipe(recipe)
        view.navigationDelegate = self
        view.uiDelegate = uiDelegate
        view.allowsBackForwardNavigationGestures = true
        view.isInspectable = true

        let slot = WebViewSlot(
            accountID: account.id,
            webView: view,
            loadState: .loading,
            lastAccessedAt: Date(),
            idleSince: Date(),
            isEphemeral: ephemeral,
            isContentRevealReady: false
        )
        slots[account.id] = slot
        coldLoadCount += 1
        // Only remount the on-screen host when *this* account is the one being shown.
        if account.id == activeAccountID {
            webViewGeneration &+= 1
            isContentRevealReady = false
        } else if WebViewStagingPolicy.shouldPark(
            isActive: false,
            isEphemeral: ephemeral
        ) {
            // Non-active keep-warm: settle at content size off-screen; freeze after load+nudge.
            parkSlotWebView(view)
        }

        let url = loadURL ?? Self.preferredURL(for: account)
        var request = URLRequest(url: url)
        if ignoreCache {
            request.cachePolicy = .reloadIgnoringLocalCacheData
        }
        let history = savedPageHistory[account.id]
        let restoresHistory = PageHistoryPolicy.restores(
            savedURL: history?.url,
            loadURL: url,
            isEphemeral: ephemeral
        )
        if restoresHistory, ignoreCache {
            freshReloadAfterRestore.insert(account.id)
        }
        let start: @MainActor () -> Void = {
            guard restoresHistory, let history else {
                view.load(request)
                return
            }
            view.interactionState = history.state
        }
        if recipe.prepareMediaCapture {
            Task { @MainActor in
                await MediaDeviceAccess.prepareForWebCapture()
                start()
            }
        } else {
            start()
        }

        if account.id == activeAccountID {
            rebindNavigationObservations()
        }
        applyFocusPolicy()
    }

    /// Provisional size so SPAs (WhatsApp) never first-measure at 0×0 before SwiftUI attach.
    /// Zero-frame boot is what left chat rows in the DOM but invisible/unpainted.
    static var provisionalWebViewFrame: CGRect {
        if let screen = NSScreen.main?.visibleFrame {
            return CGRect(
                x: 0,
                y: 0,
                width: max(800, screen.width * 0.55),
                height: max(600, screen.height * 0.65)
            )
        }
        return CGRect(x: 0, y: 0, width: 1200, height: 800)
    }

    func removeSlot(accountID: UUID) {
        cancelContentReveal(for: accountID)
        parkSettledAccountIDs.remove(accountID)
        pageEnergyGeneration.removeValue(forKey: accountID)
        pageEnergyDesiredAction.removeValue(forKey: accountID)
        loadWaitTokens.removeValue(forKey: accountID)
        freshReloadAfterRestore.remove(accountID)
        if let continuation = loadContinuations.removeValue(forKey: accountID) {
            continuation.resume(returning: .unloaded)
        }
        guard let slot = slots.removeValue(forKey: accountID) else { return }
        if !slot.isEphemeral {
            savedPageHistory[accountID] = savedHistory(of: slot)
        }
        if let hosted = slot.webView as? HostedWebView {
            hosted.isFocusAllowed = false
        }
        stagingPark.unpark(slot.webView)
        slot.webView.stopLoading()
        // Drop message handlers + user scripts before releasing WKWebView
        // (avoids residual UCC registrations across create→evict cycles).
        // Removing a name that was never registered is a no-op (makeConfiguration
        // relies on the same), so this must not depend on the account still existing.
        let ucc = slot.webView.configuration.userContentController
        ucc.removeScriptMessageHandler(forName: UnreadBridgeHandler.name)
        ucc.removeScriptMessageHandler(forName: ProfilePictureBridgeHandler.name)
        ucc.removeAllUserScripts()
        slot.webView.navigationDelegate = nil
        slot.webView.uiDelegate = nil
        slot.webView.removeFromSuperview()
        applyFocusPolicy()
    }

    private func savedHistory(of slot: WebViewSlot) -> SavedPageHistory? {
        let view = slot.webView
        guard PageHistoryPolicy.keeps(isEphemeral: slot.isEphemeral, canGoBack: view.canGoBack, url: view.url),
              let url = view.url,
              let state = view.interactionState else { return nil }
        return SavedPageHistory(state: state, url: url)
    }

    private func makeConfiguration(for recipe: Recipe) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.setValue(true, forKey: "mediaDevicesEnabled")
        // Detached warm tabs: throttle timers; full suspend would kill unread observers.
        configuration.preferences.inactiveSchedulingPolicy = .throttle
        if recipe.preferredContentMode == .desktop {
            configuration.defaultWebpagePreferences.preferredContentMode = .desktop
        }
        WebAuthnPolicy.apply(to: configuration, hide: recipe.hideWebAuthn)

        let controller = configuration.userContentController
        controller.removeScriptMessageHandler(forName: UnreadBridgeHandler.name)
        controller.removeScriptMessageHandler(forName: ProfilePictureBridgeHandler.name)
        controller.add(unreadBridge, name: UnreadBridgeHandler.name)
        // Early lite patches (e.g. IG optimize.js / leave.js) before page SPA boots.
        if let source = RecipeCatalog.shared.optimizeScriptSource(forRecipeID: recipe.id) {
            controller.addUserScript(
                WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
            )
        }
        if let source = RecipeCatalog.shared.leaveScriptSource(forRecipeID: recipe.id) {
            controller.addUserScript(
                WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
            )
        }
        if let source = RecipeCatalog.shared.unreadScriptSource(forRecipeID: recipe.id) {
            let script = WKUserScript(
                source: source,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
            controller.addUserScript(script)
        }
        if let source = RecipeCatalog.shared.profilePictureScriptSource(forRecipeID: recipe.id) {
            controller.add(profileBridge, name: ProfilePictureBridgeHandler.name)
            let script = WKUserScript(
                source: source,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
            controller.addUserScript(script)
        }
        return configuration
    }
}
