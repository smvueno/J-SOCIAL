import AppKit
import Foundation
import WebKit

import AppKit
import Foundation
import WebKit

@MainActor
@Observable
final class AccountWebViewManager: NSObject {
    static var maxWarmSlots: Int {
        PreferencesStore.shared.current.maxWarmWebViews
    }
    static let scheduledCheckTimeout: Duration = .seconds(45)

    let profileStore: WebProfileStore
    let accountStore: AccountStore
    let unreadProbe: UnreadProbe
    let uiDelegate = WebViewPermissionHandler()

    var slots: [UUID: WebViewSlot] = [:]
    var loadContinuations: [UUID: CheckedContinuation<AccountLoadState, Never>] = [:]
    var loadWaitTokens: [UUID: UUID] = [:]
    var unreadCheckNavigatingAccountIDs: Set<UUID> = []
    var ephemeralAccountIDs: Set<UUID> = []
    /// Per-account coalesce for overlapping background wakes (startup ∥ scheduled).
    var backgroundChecksInFlight: [UUID: Task<UnreadSnapshot?, Never>] = [:]
    /// SPA sites (IG/WA/Gmail) use History API — navigationDelegate often never fires.
    var navigationObservations: [NSKeyValueObservation] = []

    var activeAccountID: UUID?
    var loadState: AccountLoadState = .unloaded
    var lastErrorMessage: String?
    /// Mirrors active web view history — refreshed on navigation / account switch.
    var canGoBack = false
    /// Bumps only when the *active* account’s `WKWebView` instance is replaced so SwiftUI
    /// remounts the host (account ID alone stays the same on Home / recover). Background
    /// slot creates must not bump — that remounted the visible tab and looked like a refresh.
    var webViewGeneration: UInt64 = 0
    /// UI fade: true once content is ready-enough (didCommit + delay, or warm already-loaded).
    /// Independent of `loadState` so cover can hide before `didFinish`.
    var isContentRevealReady = false
    /// Per-account delayed reveal tasks (cancelled on reload / slot remove).
    var contentRevealTasks: [UUID: Task<Void, Never>] = [:]

    /// Off-screen park so keep-warm slots settle at real content size before soft-freeze.
    let stagingPark = WebViewStagingPark()
    /// Last content-pane size from the visible host (or window chrome estimate).
    var reportedContentSize: CGSize = .zero
    /// Size currently waiting in the debounce window (avoids restarting on every layout tick).
    var pendingReportedContentSize: CGSize = .zero
    var contentSizeDebounceTask: Task<Void, Never>?
    /// Parked account IDs that already got one layout nudge + freeze for the current web view.
    var parkSettledAccountIDs: Set<UUID> = []
    /// Recent `recoverDeadSlot` times — stops content-process death reload storms.
    var recentWebContentRecoverTimes: [UUID: [Date]] = [:]
    /// After leave-to-list, block `persistURL` from replacing the thread Resume URL with the list.
    /// Cleared on warm select after restore (and on removeSlot). Keep until then so a late
    /// leave-to-list commit cannot overwrite lastURL during the restore window.
    var freezeLastURLAccountIDs: Set<UUID> = []
    /// Bumps on every freeze/thaw request so stale JS completions cannot win the race.
    var pageEnergyGeneration: [UUID: UInt64] = [:]
    /// Last requested soft-freeze vs thaw per account (for stale-completion repair).
    var pageEnergyDesiredAction: [UUID: PageEnergyAction] = [:]

    /// Counts cold `load()` calls — used by tests to verify warm reattach skips reload.
    var coldLoadCount = 0
    /// Counts completed scheduled check wakes.
    var scheduledCheckCount = 0

    /// Fired after background/scheduled/navigation probes (and bridge push).
    var onUnreadProbed: ((UUID, UnreadSnapshot?) -> Void)?

    @ObservationIgnored
    var unreadBridge: UnreadBridgeHandler!
    @ObservationIgnored
    var profileBridge: ProfilePictureBridgeHandler!

    /// Fired when the JS profile picture bridge delivers new bytes.
    var onProfilePictureCaptured: ((UUID, Data) -> Void)?

    init(
        accountStore: AccountStore,
        profileStore: WebProfileStore = WebProfileStore(),
        unreadProbe: UnreadProbe? = nil
    ) {
        self.accountStore = accountStore
        self.profileStore = profileStore
        self.unreadProbe = unreadProbe ?? RecipeUnreadProbe()
        super.init()
        uiDelegate.accountForWebView = { [weak self] webView in
            self?.account(for: webView)
        }
        let bridge = UnreadBridgeHandler { [weak self] webView in
            self?.accountID(for: webView)
        }
        bridge.onSnapshot = { [weak self] accountID, snapshot in
            self?.onUnreadProbed?(accountID, snapshot)
        }
        self.unreadBridge = bridge

        let profile = ProfilePictureBridgeHandler { [weak self] webView in
            self?.accountID(for: webView)
        }
        profile.onCaptured = { [weak self] accountID, data in
            self?.onProfilePictureCaptured?(accountID, data)
        }
        self.profileBridge = profile
    }

    func accountID(for webView: WKWebView) -> UUID? {
        slots.first(where: { $0.value.webView === webView })?.key
    }

    func account(for webView: WKWebView) -> Account? {
        guard let accountID = accountID(for: webView) else {
            return nil
        }
        return accountStore.account(id: accountID)
    }

    var webView: WKWebView? {
        guard let activeAccountID else { return nil }
        return slots[activeAccountID]?.webView
    }

    var warmSlotCount: Int { slots.count }

    func lifecycleState(for accountID: UUID) -> WebViewLifecycleState {
        if accountID == activeAccountID { return .active }
        if slots[accountID] != nil { return .warm }
        return .cold
    }

    func isWarm(accountID: UUID) -> Bool {
        slots[accountID] != nil
    }

    /// Debug-only slot access for CPU telemetry sampling.
    func webViewForDebug(accountID: UUID) -> WKWebView? {
        slots[accountID]?.webView
    }
}
