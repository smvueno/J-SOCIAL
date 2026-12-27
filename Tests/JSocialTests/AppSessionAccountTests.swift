import AppKit
import Foundation
import Testing
@testable import JSocial

/// Account actions on `AppSession`, built so nothing can reach the real
/// `~/Library/Application Support/J-SOCIAL/` or the network:
/// - `AccountStore` file + icon files live under a temp root (`IsolatedAppSupportFileManager`).
/// - `startsBackgroundWork: false` skips the icon-cache warm, legacy purge, icon fetches, timers.
/// - `NotificationCoordinator(center: nil)` never touches `UNUserNotificationCenter`.
/// - Web view crypto delegate gets a fixed key (no real key file, no Keychain).
/// - Seeded accounts use `data:` URLs; drafts use monogram/custom-image icons only (never
///   `.serviceIcon`, the only source that reaches `ServiceIconFetcher`), and a localhost URL.
@Suite("AppSessionAccounts")
@MainActor
struct AppSessionAccountTests {
    @MainActor
    private struct Fixture {
        let session: AppSession
        let store: AccountStore
        let root: URL
        let fileManager: FileManager
        let deletedProfiles: AsyncStream<UUID>
        var manager: AccountWebViewManager { session.webManager }
    }

    private func makeFixture(accountCount: Int = 3, sharedProfileID: UUID? = nil) throws -> Fixture {
        let root = try TestSupport.temporaryDirectory()
        let fileManager = TestSupport.IsolatedAppSupportFileManager(root: root)
        let store = try AccountStore(
            fileURL: root.appendingPathComponent("accounts.json"),
            fileManager: fileManager
        )
        // Replace the seed (real Instagram/WhatsApp URLs) before anything can load it.
        let accounts = (0 ..< accountCount).map { index in
            Account(
                recipeID: RecipeID.custom,
                shortLabel: "T\(index)",
                profileID: index < 2 ? sharedProfileID ?? UUID() : UUID(),
                defaultURL: URL(string: "data:text/html,%3Ch1%3E\(index)%3C/h1%3E")!,
                sortOrder: index
            )
        }
        try store.replaceAll(accounts)
        let (deletedProfiles, deleted) = AsyncStream.makeStream(of: UUID.self)
        let manager = AccountWebViewManager(
            accountStore: store,
            profileStore: WebProfileStore(
                cryptoDelegate: WebsiteDataStoreCryptoDelegate(masterKey: Data(repeating: 7, count: 16)),
                removeData: { deleted.yield($0) },
                sleep: { _ in }
            )
        )
        let session = AppSession(
            accountStore: store,
            webManager: manager,
            unread: UnreadCoordinator(accountStore: store),
            notifications: NotificationCoordinator(center: nil),
            fileManager: fileManager,
            startsBackgroundWork: false
        )
        return Fixture(
            session: session,
            store: store,
            root: root,
            fileManager: fileManager,
            deletedProfiles: deletedProfiles
        )
    }

    private func draft(
        label: String = "New",
        url: String = "http://127.0.0.1:1/",
        iconSource: AccountIconSource = .monogram,
        pendingIcon: URL? = nil
    ) -> AccountDraft {
        AccountDraft(
            recipeID: RecipeID.custom,
            shortLabel: label,
            defaultURLString: url,
            iconKind: iconSource == .customImage ? .customImage : .monogram,
            iconValue: nil,
            iconSource: iconSource,
            iconSlugText: "",
            pendingIconFileURL: pendingIcon,
            hasStoredCustomIcon: false,
            keepAlivePolicy: .smartWarm,
            checkIntervalSeconds: 300,
            idleCoolSeconds: AccountKeepAliveLimits.defaultIdleCoolSeconds,
            isMuted: false,
            openExternalLinks: false
        )
    }

    private func writePNG(in root: URL, name: String = "pic.png") throws -> URL {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        let url = root.appendingPathComponent(name)
        try rep.representation(using: .png, properties: [:])!.write(to: url)
        return url
    }

    /// Resolves on the manager's own `didFinish` signal. Checking `document.readyState`
    /// is not enough: the initial `about:blank` already reports "complete" while the
    /// account page is still loading, and that page then replaces anything installed.
    private func waitForActivePageLoaded(_ manager: AccountWebViewManager) async {
        while true {
            switch manager.loadState {
            case .loaded:
                return
            case .failed(let message):
                Issue.record("Page load failed: \(message)")
                return
            default:
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    withObservationTracking { _ = manager.loadState } onChange: { cont.resume() }
                }
            }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func tooSmallProfilePictureTellsThePageToRetry() async throws {
        let f = try makeFixture()
        let id = try #require(f.session.selectedAccountID)
        let webView = try #require(f.manager.slots[id]?.webView)
        await waitForActivePageLoaded(f.manager)
        _ = try await webView.evaluateJavaScript(
            "window.__rejected = 0; window.__jsocialProfileRejected = function () { window.__rejected++; }; 0"
        )

        f.session.applyProfilePicture(data: Data(repeating: 1, count: 500), for: id)

        // Scripts on one web view run in the order they were sent, so the rejection
        // has run by the time this read does.
        let rejected = try await webView.evaluateJavaScript("window.__rejected") as? Int
        #expect(rejected == 1)
        #expect(f.store.account(id: id)?.iconSource != .profilePicture)
    }

    @Test
    func addAccountStoresSelectsAndActivates() throws {
        let f = try makeFixture()
        let account = try f.session.addAccount(from: draft(label: "Fresh"))

        #expect(f.store.account(id: account.id)?.shortLabel == "Fresh")
        #expect(f.session.selectedAccountID == account.id)
        #expect(f.session.unread.count(for: account.id) == 0)
        #expect(f.manager.activeAccountID == account.id)
    }

    @Test
    func addAccountWithInvalidDraftThrowsAndStoresNothing() throws {
        let f = try makeFixture()
        let before = f.store.accounts.map(\.id)
        let selected = f.session.selectedAccountID

        #expect(throws: AccountStoreError.invalidDraft) {
            try f.session.addAccount(from: draft(label: "   "))
        }
        #expect(throws: AccountStoreError.invalidDraft) {
            try f.session.addAccount(from: draft(url: "not a url"))
        }
        #expect(f.store.accounts.map(\.id) == before)
        #expect(f.session.selectedAccountID == selected)
    }

    @Test
    func addAccountRollsBackWhenIconImportFails() throws {
        let f = try makeFixture()
        let before = f.store.accounts.map(\.id)
        let selected = f.session.selectedAccountID
        let active = f.manager.activeAccountID

        let missing = f.root.appendingPathComponent("does-not-exist.png")
        let notAnImage = f.root.appendingPathComponent("note.png")
        try Data("plain text".utf8).write(to: notAnImage)

        for pending in [missing, notAnImage] {
            #expect(throws: AccountStoreError.invalidIcon) {
                try f.session.addAccount(
                    from: draft(label: "Half", iconSource: .customImage, pendingIcon: pending)
                )
            }
            #expect(f.store.accounts.map(\.id) == before)
            #expect(f.store.accounts.contains { $0.shortLabel == "Half" } == false)
            #expect(f.session.selectedAccountID == selected)
            #expect(f.manager.activeAccountID == active)
        }
    }

    @Test
    func updateAccountChangesFieldsAndKeepsIdentityAndSelection() throws {
        let f = try makeFixture()
        let id = f.store.orderedAccounts()[0].id
        let selected = f.session.selectedAccountID

        var d = draft(label: "Renamed", url: "http://127.0.0.1:2/path")
        d.isMuted = true
        d.keepAlivePolicy = .alwaysWarm
        try f.session.updateAccount(id: id, from: d)

        let updated = try #require(f.store.account(id: id))
        #expect(updated.shortLabel == "Renamed")
        #expect(updated.defaultURL.absoluteString == "http://127.0.0.1:2/path")
        #expect(updated.isMuted)
        #expect(updated.keepAlivePolicy == .alwaysWarm)
        #expect(f.store.accounts.count == 3)
        #expect(f.session.selectedAccountID == selected)
    }

    @Test
    func updateUnknownAccountThrows() throws {
        let f = try makeFixture()
        #expect(throws: AccountStoreError.invalidDraft) {
            try f.session.updateAccount(id: UUID(), from: draft())
        }
        #expect(f.store.accounts.count == 3)
    }

    @Test
    func updateAccountSwitchingIconSourceRemovesPreviousIconFile() throws {
        let f = try makeFixture()
        let png = try writePNG(in: f.root)
        let account = try f.session.addAccount(
            from: draft(label: "Pic", iconSource: .customImage, pendingIcon: png)
        )
        let iconURL = try AccountIconStore.iconFileURL(
            for: account.id, source: .customImage, fileManager: f.fileManager
        )
        #expect(FileManager.default.fileExists(atPath: iconURL.path))

        try f.session.updateAccount(id: account.id, from: draft(label: "Pic", iconSource: .monogram))

        #expect(FileManager.default.fileExists(atPath: iconURL.path) == false)
        #expect(f.store.account(id: account.id)?.iconSource == .monogram)
    }

    @Test
    func removeSelectedAccountMovesSelectionAndTearsDown() throws {
        let f = try makeFixture()
        let ordered = f.store.orderedAccounts().map(\.id)
        let removed = ordered[0]
        #expect(f.session.selectedAccountID == removed)
        #expect(f.manager.activeAccountID == removed)
        #expect(f.manager.isWarm(accountID: removed))
        f.session.unread.setCount(3, for: removed)

        try f.session.removeAccount(id: removed)

        #expect(f.store.account(id: removed) == nil)
        #expect(f.session.selectedAccountID == ordered[1])
        #expect(f.manager.activeAccountID == ordered[1])
        #expect(f.manager.isWarm(accountID: removed) == false)
        #expect(f.manager.lifecycleState(for: removed) == .cold)
        #expect(f.session.unread.counts[removed] == nil)
    }

    @Test
    func removeAccountDeletesItsSavedLoginAfterTeardown() async throws {
        let f = try makeFixture()
        let account = f.store.orderedAccounts()[0]

        try f.session.removeAccount(id: account.id)

        var deleted = f.deletedProfiles.makeAsyncIterator()
        #expect(await deleted.next() == account.profileID)
        #expect(f.manager.isWarm(accountID: account.id) == false)
    }

    @Test
    func profileStillUsedByAnotherAccountIsNotDeleted() async throws {
        let shared = UUID()
        let f = try makeFixture(sharedProfileID: shared)
        let ordered = f.store.orderedAccounts()
        #expect(ordered[0].profileID == shared && ordered[1].profileID == shared)

        try f.session.removeAccount(id: ordered[0].id)
        try f.session.removeAccount(id: ordered[2].id)

        var deleted = f.deletedProfiles.makeAsyncIterator()
        #expect(await deleted.next() == ordered[2].profileID)
    }

    @Test
    func backgroundCheckInFlightCreatesNothingAfterRemoval() async throws {
        let f = try makeFixture()
        let sleeping = f.store.orderedAccounts()[2]
        #expect(f.manager.isWarm(accountID: sleeping.id) == false)

        let check = Task { await f.manager.performBackgroundCheck(accountID: sleeping.id, purpose: .scheduledWake) }
        for _ in 0 ..< 100 where f.manager.slots[sleeping.id] == nil {
            await Task.yield()
        }
        #expect(f.manager.slots[sleeping.id] != nil)

        try f.session.removeAccount(id: sleeping.id)
        let result = await check.value

        #expect(result == nil)
        #expect(f.manager.slots[sleeping.id] == nil)
        #expect(f.session.unread.counts[sleeping.id] == nil)
        var deleted = f.deletedProfiles.makeAsyncIterator()
        #expect(await deleted.next() == sleeping.profileID)
    }

    @Test
    func removeNonSelectedAccountKeepsSelection() throws {
        let f = try makeFixture()
        let ordered = f.store.orderedAccounts().map(\.id)
        let selected = ordered[0]

        try f.session.removeAccount(id: ordered[2])

        #expect(f.store.account(id: ordered[2]) == nil)
        #expect(f.session.selectedAccountID == selected)
        #expect(f.manager.activeAccountID == selected)
        #expect(f.manager.isWarm(accountID: ordered[2]) == false)
    }

    @Test
    func removeLastAccountClearsSelectionAndManager() throws {
        let f = try makeFixture(accountCount: 1)
        let only = f.store.accounts[0].id

        try f.session.removeAccount(id: only)

        #expect(f.store.accounts.isEmpty)
        #expect(f.session.selectedAccountID == nil)
        #expect(f.manager.activeAccountID == nil)
        #expect(f.manager.isWarm(accountID: only) == false)
    }

    @Test
    func zeroAccountsStartWithNothingSelectedAndBackgroundWorkIsSafe() async throws {
        let f = try makeFixture(accountCount: 0)

        #expect(f.session.selectedAccountID == nil)
        #expect(f.session.selectedAccount == nil)
        #expect(f.manager.activeAccountID == nil)
        f.session.refreshAccounts()
        f.session.resumeBackgroundWork()
        f.session.pauseBackgroundWork()
        await f.session.scheduledChecks.tick()
        await f.session.startupWarm.run()
        #expect(f.session.unread.globalTotal() == 0)
        #expect(f.session.pinnedAccountCount == 0)
    }

    @Test
    func selectAfterClearCurrentViewActivatesAgain() throws {
        let f = try makeFixture()
        let id = try #require(f.session.selectedAccountID)
        #expect(f.manager.activeAccountID == id)

        f.manager.clearCurrentView()
        #expect(f.manager.activeAccountID == nil)

        f.session.select(id)
        #expect(f.manager.activeAccountID == id)
        #expect(f.manager.isWarm(accountID: id))
    }

    @Test
    func iconFilesLiveOnlyUnderTheIsolatedRoot() throws {
        let f = try makeFixture()
        let png = try writePNG(in: f.root)
        let account = try f.session.addAccount(
            from: draft(label: "Pic", iconSource: .customImage, pendingIcon: png)
        )

        let iconURL = try AccountIconStore.iconFileURL(
            for: account.id, source: .customImage, fileManager: f.fileManager
        )
        let rootPath = f.root.resolvingSymlinksInPath().path
        #expect(iconURL.resolvingSymlinksInPath().path.hasPrefix(rootPath + "/"))
        #expect(iconURL.path.contains("/Library/Application Support/J-SOCIAL/icons/"))
        #expect(AccountIconStore.hasIcon(
            for: account.id, source: .customImage, fileManager: f.fileManager
        ))
        #expect(FileManager.default.fileExists(atPath: iconURL.path))

        // Removing the account deletes its icons from the isolated directory too.
        try f.session.removeAccount(id: account.id)
        #expect(FileManager.default.fileExists(atPath: iconURL.path) == false)
        #expect(f.store.accounts.count == 3)
    }

    @Test
    func numberKeySelectsThatPositionInTheTopBar() throws {
        let f = try makeFixture()
        let ordered = f.store.orderedAccounts().map(\.id)

        f.session.selectAccount(number: 3)
        #expect(f.session.selectedAccountID == ordered[2])

        f.session.selectAccount(number: 4)
        #expect(f.session.selectedAccountID == ordered[2])
    }

    @Test
    func commandsAreOffWithoutAccounts() throws {
        let f = try makeFixture(accountCount: 0)
        #expect(f.session.commandAvailability == AppCommandAvailability(hasSelection: false, pageCanGoBack: false))
        f.session.reloadSelectedPage()
        f.session.goToStartPage()
        #expect(f.session.selectedAccountID == nil)
        #expect(f.manager.activeAccountID == nil)
    }

    @Test
    func newAccountRequestWaitsUntilAWindowTakesIt() throws {
        let f = try makeFixture()
        #expect(!f.session.isNewAccountRequested)

        f.session.requestNewAccount()
        #expect(f.session.isNewAccountRequested)
        #expect(f.session.takeNewAccountRequest())
        #expect(!f.session.isNewAccountRequested)
        #expect(!f.session.takeNewAccountRequest())

        f.session.requestNewAccount()
        #expect(f.session.takeNewAccountRequest())
    }

    @Test
    func closedPageOpensAgainOnReloadOrClick() throws {
        let f = try makeFixture()
        let selected = try #require(f.session.selectedAccountID)
        #expect(f.manager.activeAccountID == selected)

        f.session.closeCurrentPage()
        #expect(f.manager.activeAccountID == nil)
        #expect(f.session.selectedAccountID == selected)

        f.session.reloadSelectedPage()
        #expect(f.manager.activeAccountID == selected)

        f.session.closeCurrentPage()
        f.session.select(selected)
        #expect(f.manager.activeAccountID == selected)
    }
}
