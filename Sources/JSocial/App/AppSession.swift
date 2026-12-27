import Foundation
import SwiftUI

@MainActor
@Observable
final class AppSession {
    let accountStore: AccountStore
    let webManager: AccountWebViewManager
    let scheduledChecks: ScheduledCheckCoordinator
    let startupWarm: StartupWarmCoordinator
    let warmUnread: WarmUnreadTicker
    let unread: UnreadCoordinator
    let dockBadge: DockBadgeCoordinator
    let notifications: NotificationCoordinator
    var selectedAccountID: UUID?
    /// Used for every `AccountIconStore` call (tests pass an isolated one).
    private let fileManager: FileManager

    init(
        accountStore: AccountStore,
        webManager: AccountWebViewManager? = nil,
        unread: UnreadCoordinator? = nil,
        dockBadge: DockBadgeCoordinator = DockBadgeCoordinator(),
        notifications: NotificationCoordinator = NotificationCoordinator(),
        fileManager: FileManager = .default,
        startsBackgroundWork: Bool = true
    ) {
        self.fileManager = fileManager
        self.accountStore = accountStore
        let manager = webManager ?? AccountWebViewManager(accountStore: accountStore)
        self.webManager = manager
        self.dockBadge = dockBadge
        self.notifications = notifications
        let unreadCoord = unread
            ?? UnreadCoordinator(accountStore: accountStore, notifications: notifications)
        self.unread = unreadCoord
        self.scheduledChecks = ScheduledCheckCoordinator(accountStore: accountStore, webManager: manager)
        let warm = StartupWarmCoordinator(accountStore: accountStore, webManager: manager)
        self.startupWarm = warm
        self.warmUnread = WarmUnreadTicker(accountStore: accountStore, webManager: manager)
        self.selectedAccountID = accountStore.orderedAccounts().first?.id

        // Pre-fetch and render every recipe's Simple Icons logo so users see
        // a docked, fully-rendered brand mark the first time they pick it.
        // No-op if the cache is already warm.
        if startsBackgroundWork {
            ServiceIconFetcher.shared.warmCacheIfNeeded()
            AccountIconStore.purgeLegacyIconFiles(fileManager: fileManager)
            accountStore.scheduleMissingServiceIconFetches()
        }

        unreadCoord.onCountsChanged = { [weak self] in
            self?.refreshDockBadge()
        }
        self.notifications.onSelectAccount = { [weak self] id in
            self?.select(id)
        }
        self.notifications.onDebug = { line in
            AccountWebViewManager.appendSharedDebugLog(line)
        }
        self.notifications.syncViewingAccount(selectedAccountID)

        manager.onUnreadProbed = { [weak self] accountID, snapshot in
            self?.unread.applyProbe(snapshot, for: accountID)
        }
        manager.onProfilePictureCaptured = { [weak self] accountID, data in
            self?.applyProfilePicture(data: data, for: accountID)
        }

        warm.selectedAccountID = { [weak self] in self?.selectedAccountID }

        if let selectedAccountID {
            markSelected(selectedAccountID)
            self.webManager.select(accountID: selectedAccountID)
        }
        refreshDockBadge()
        if startsBackgroundWork {
            scheduledChecks.start()
            startupWarm.start()
            warmUnread.start()
        }
    }

    /// Shown once after launch when the accounts file could not be read in full.
    var accountsLoadIssue: AccountsLoadIssue? {
        accountStore.loadIssue
    }

    func acknowledgeAccountsLoadIssue() {
        accountStore.clearLoadIssue()
    }

    var selectedAccount: Account? {
        guard let selectedAccountID else { return nil }
        return accountStore.account(id: selectedAccountID)
    }

    func select(_ accountID: UUID) {
        guard selectedAccountID != accountID || webManager.activeAccountID != accountID else { return }
        selectedAccountID = accountID
        notifications.syncViewingAccount(accountID)
        markSelected(accountID)
        webManager.select(accountID: accountID)
    }

    func resetToStartPage(_ accountID: UUID) {
        guard accountStore.account(id: accountID) != nil else { return }
        selectedAccountID = accountID
        notifications.syncViewingAccount(accountID)
        markSelected(accountID)
        webManager.resetToStartPage(for: accountID)
    }

    // MARK: Menu commands and toolbar

    /// Set by File → New Account and kept until a main window takes it, so a window opened
    /// by the same command still shows the Add Account sheet.
    private(set) var isNewAccountRequested = false

    func requestNewAccount() {
        isNewAccountRequested = true
    }

    /// Clears the request; true when there was one.
    func takeNewAccountRequest() -> Bool {
        defer { isNewAccountRequested = false }
        return isNewAccountRequested
    }

    var commandAvailability: AppCommandAvailability {
        AppCommandAvailability(hasSelection: selectedAccount != nil, pageCanGoBack: webManager.canGoBack)
    }

    func reloadSelectedPage() {
        guard let id = selectedAccountID, commandAvailability.canReload else { return }
        switch AppCommandPolicy.reloadAction(
            loadState: webManager.loadState,
            pageIsOpen: webManager.activeAccountID != nil
        ) {
        case .retry: webManager.retry()
        case .reload: webManager.reload()
        case .reopen: webManager.select(accountID: id)
        }
    }

    func goBack() {
        guard commandAvailability.canGoBack else { return }
        webManager.goBack()
    }

    func goToStartPage() {
        guard let id = selectedAccountID, commandAvailability.canGoToStartPage else { return }
        resetToStartPage(id)
    }

    /// Unloads the page on screen to free memory; the account stays selected and
    /// opens again on Reload Page or a click on it.
    func closeCurrentPage() {
        guard selectedAccountID != nil else { return }
        webManager.clearCurrentView()
    }

    /// ⌘1 … ⌘9: the account at that position in the top bar.
    func selectAccount(number: Int) {
        guard let account = AppCommandPolicy.item(number: number, in: accountStore.orderedAccounts()) else {
            return
        }
        select(account.id)
    }

    func refreshDockBadge() {
        dockBadge.update(total: unread.globalTotal())
    }

    func sendTestNotification() {
        guard let account = selectedAccount else { return }
        Task {
            await notifications.sendTestNotification(for: account)
        }
    }

    func pauseBackgroundWork() {
        scheduledChecks.pause()
        startupWarm.pause()
        warmUnread.pause()
    }

    func resumeBackgroundWork() {
        scheduledChecks.resume()
        startupWarm.resume()
        warmUnread.resume()
    }

    func refreshAccounts() {
        let ids = Set(accountStore.accounts.map(\.id))
        if let current = selectedAccountID, !ids.contains(current) {
            let next = accountStore.orderedAccounts().first?.id
            selectedAccountID = next
            notifications.syncViewingAccount(next)
            if let next {
                markSelected(next)
                webManager.select(accountID: next)
            } else {
                webManager.clearCurrentView()
            }
        }
        scheduledChecks.syncSchedule()
        refreshDockBadge()
    }

    @discardableResult
    func addAccount(from draft: AccountDraft) throws -> Account {
        guard draft.isValid, let url = draft.validatedURL() else {
            throw AccountStoreError.invalidDraft
        }
        let account = Account(
            recipeID: draft.recipeID,
            shortLabel: draft.trimmedShortLabel,
            defaultURL: url,
            isMuted: draft.isMuted,
            sortOrder: accountStore.nextSortOrder(),
            iconKind: draft.iconKind,
            iconValue: draft.resolvedIconValue(),
            iconSource: draft.iconSource,
            iconSlug: draft.resolvedIconSlug(),
            keepAlivePolicy: draft.keepAlivePolicy,
            checkIntervalSeconds: draft.clampedCheckIntervalSeconds,
            idleCoolSeconds: draft.clampedIdleCoolSeconds,
            openExternalLinks: draft.openExternalLinks,
            allowedHostSuffixes: []
        )
        try accountStore.add(account)
        do {
            try applyIconFiles(from: draft, accountID: account.id, previousSource: nil)
        } catch {
            try? accountStore.delete(id: account.id)
            throw error
        }
        unread.setCount(0, for: account.id)
        select(account.id)
        scheduledChecks.syncSchedule()
        refreshDockBadge()
        return account
    }

    func updateAccount(id: UUID, from draft: AccountDraft) throws {
        guard var account = accountStore.account(id: id),
              draft.isValid,
              let url = draft.validatedURL()
        else {
            throw AccountStoreError.invalidDraft
        }
        let previous = account
        let previousSource = account.iconSource
        account.shortLabel = draft.trimmedShortLabel
        account.defaultURL = url
        account.iconKind = draft.iconKind
        account.iconValue = draft.resolvedIconValue()
        account.iconSource = draft.iconSource
        account.iconSlug = draft.resolvedIconSlug()
        account.keepAlivePolicy = draft.keepAlivePolicy
        account.checkIntervalSeconds = draft.clampedCheckIntervalSeconds
        account.idleCoolSeconds = draft.clampedIdleCoolSeconds
        account.isMuted = draft.isMuted
        account.openExternalLinks = draft.openExternalLinks
        account.allowedHostSuffixes = []
        account.recipeID = draft.recipeID
        account.groupID = RecipeCatalog.shared.recipe(id: draft.recipeID).groupId
        try accountStore.update(account)
        webManager.applyAccountEdit(from: previous, to: account)
        try applyIconFiles(from: draft, accountID: id, previousSource: previousSource)
        scheduledChecks.syncSchedule()
        refreshDockBadge()
    }

    func removeAccount(id: UUID) throws {
        let profileID = accountStore.account(id: id)?.profileID
        try accountStore.delete(id: id)
        webManager.removeAccount(id)
        unread.removeAccount(id)
        refreshAccounts()
        guard let profileID else { return }
        // A later main-actor turn, so the torn-down web view has let go of the profile.
        let profiles = webManager.profileStore
        let store = accountStore
        Task {
            await profiles.deleteProfile(profileID) {
                store.accounts.contains { $0.profileID == profileID }
            }
        }
    }

    private func markSelected(_ accountID: UUID) {
        guard var account = accountStore.account(id: accountID) else { return }
        account.lastSelectedAt = Date()
        try? accountStore.update(account)
    }

    private func applyIconFiles(
        from draft: AccountDraft,
        accountID: UUID,
        previousSource: AccountIconSource?
    ) throws {
        // Wipe the previous source's file so it can't be mistaken for the new one
        // when the new source hasn't fetched its image yet (e.g. user switches
        // from Service icon → Profile picture before the bridge delivers bytes).
        if let previousSource, previousSource != draft.iconSource {
            AccountIconStore.deleteIcon(for: accountID, source: previousSource, fileManager: fileManager)
        }
        switch draft.iconSource {
        case .customImage:
            if let pending = draft.pendingIconFileURL {
                try AccountIconStore.importImage(
                    from: pending,
                    accountID: accountID,
                    iconSource: .customImage,
                    fileManager: fileManager
                )
            }
        case .serviceIcon, .profilePicture:
            // Image arrives later via the fetcher / bridge — leave the new
            // source's file untouched (empty until delivered).
            break
        case .monogram, .sfSymbol:
            // No file involved; previous-image cleanup already handled above.
            break
        }
    }

    /// Persist a freshly-captured profile picture for the given account. Silent
    /// on failure — the user can re-trigger via the editor.
    func applyProfilePicture(data: Data, for accountID: UUID) {
        let label = accountStore.account(id: accountID)?.shortLabel ?? accountID.uuidString
        let recipeID = accountStore.account(id: accountID)?.recipeID ?? ""
        let recipeMin = RecipeCatalog.shared.recipe(id: recipeID).minProfilePictureBytes
        if let reason = ProfilePictureAcceptPolicy.sizeRejectionReason(
            byteCount: data.count,
            recipeMinBytes: recipeMin
        ) {
            webManager.rejectProfilePicture(for: accountID, reason: reason, byteCount: data.count)
            return
        }
        guard let _ = try? AccountIconStore.importImage(
            data: data,
            accountID: accountID,
            iconSource: .profilePicture,
            fileManager: fileManager
        ) else {
            AccountWebViewManager.appendSharedDebugLog("profile-save \(label)\tfail")
            return
        }
        AccountWebViewManager.appendSharedDebugLog("profile-save \(label)\tok bytes=\(data.count)")
        guard var account = accountStore.account(id: accountID) else { return }
        // File is cached for later; only drive the dock when user chose Profile.
        guard ProfilePictureAcceptPolicy.shouldRevealOnDock(iconSource: account.iconSource) else {
            AccountWebViewManager.appendSharedDebugLog(
                "profile-save \(label)\tcached only source=\(account.iconSource.rawValue)"
            )
            return
        }
        account.iconSource = .profilePicture
        account.iconKind = .customImage
        account.iconValue = "profile"
        account.updatedAt = Date()
        try? accountStore.update(account)
    }

    /// Warm each profile-capable account and re-run its avatar recipe (debug / repair).
    func refetchAllProfilePictures() async {
        let previous = webManager.activeAccountID
        for account in accountStore.orderedAccounts() {
            guard RecipeCatalog.shared.recipe(id: account.recipeID).profilePicture else { continue }
            webManager.select(accountID: account.id)
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            await webManager.evaluateProfilePictureScript(for: account.id)
        }
        if let previous {
            webManager.select(accountID: previous)
        }
    }

    var pinnedAccountCount: Int {
        accountStore.accounts.filter { $0.keepAlivePolicy == .alwaysWarm }.count
    }

    var maxWarmSlots: Int {
        PreferencesStore.shared.current.maxWarmWebViews
    }

    /// Pin → `alwaysWarm`. Unpin → app default keep-alive from Settings.
    func setPinned(_ accountID: UUID, pinned: Bool) {
        guard var account = accountStore.account(id: accountID) else { return }
        if pinned {
            account.keepAlivePolicy = .alwaysWarm
        } else if account.keepAlivePolicy == .alwaysWarm {
            account.keepAlivePolicy = PreferencesStore.shared.current.defaultKeepAlivePolicy
        } else {
            return
        }
        try? accountStore.update(account)
        scheduledChecks.syncSchedule()
    }

    func setMuted(_ accountID: UUID, muted: Bool) {
        guard var account = accountStore.account(id: accountID) else { return }
        account.isMuted = muted
        try? accountStore.update(account)
    }

    /// Batch dock reorder (SwiftUI `onMove` shape). One disk save via the store.
    func reorderAccounts(fromOffsets source: IndexSet, toOffset destination: Int) {
        try? accountStore.reorderAccounts(fromOffsets: source, toOffset: destination)
    }
}
