import Foundation

/// Single owner of unread counts + notify-on-activity (badge refresh via `onCountsChanged`).
@MainActor
@Observable
final class UnreadCoordinator {
    private(set) var counts: [UUID: Int] = [:]
    /// Test/observation: banners that passed policy (may still be suppressed by nil queue).
    private(set) var bannersEnqueued = 0
    private var lastActivityKey: [UUID: String] = [:]
    /// Saved baseline read back after a restart; covers lines until a complete map replaces it.
    private var restoredFingerprints: [UUID: ActivityFingerprint] = [:]
    private var notifiedCounts: [UUID: Int] = [:]
    private var countOnlyNotified: [UUID: Int] = [:]
    private var recentLines: [UUID: RecentActivityMemory] = [:]
    /// Weak count↑ waiting briefly for an activity-map probe (title-before-list).
    private var pendingWeakNotifyTasks: [UUID: Task<Void, Never>] = [:]
    /// Last good sender/preview for banners when a probe only has a count (off-list).
    private var lastBannerHint: [UUID: (sender: String?, preview: String?)] = [:]
    private let accountStore: AccountStore
    private let notificationQueue: NotificationQueue?
    /// How long to wait for a rich activity probe before a weak count↑ banner.
    var weakCountAwaitNanoseconds: UInt64 = 700_000_000

    var onCountsChanged: (() -> Void)?

    init(
        accountStore: AccountStore,
        notifications: NotificationCoordinator? = nil
    ) {
        self.accountStore = accountStore
        self.notificationQueue = notifications.map { NotificationQueue(notifications: $0) }
        var migratedAccountIDs: [UUID] = []
        for account in accountStore.accounts {
            counts[account.id] = max(0, account.unreadCount)
            notifiedCounts[account.id] = max(0, account.notifiedUnreadCount)
            countOnlyNotified[account.id] = account.countOnlyNotified
            recentLines[account.id] = account.recentActivityKey.flatMap(RecentActivityMemory.init(stored:))
            guard let key = account.notifiedActivityKey else { continue }
            if let fingerprint = ActivityFingerprint(stored: key) {
                restoredFingerprints[account.id] = fingerprint
                lastActivityKey[account.id] = ""
            } else {
                lastActivityKey[account.id] = key
                if !key.isEmpty { migratedAccountIDs.append(account.id) }
            }
        }
        for id in migratedAccountIDs { syncAccount(id) }
    }

    func count(for accountID: UUID) -> Int {
        counts[accountID] ?? 0
    }

    @discardableResult
    func setCount(_ value: Int, for accountID: UUID) -> Bool {
        guard value >= 0 else { return false }
        counts[accountID] = value
        syncAccount(accountID)
        return true
    }

    func removeAccount(_ accountID: UUID) {
        pendingWeakNotifyTasks[accountID]?.cancel()
        pendingWeakNotifyTasks.removeValue(forKey: accountID)
        counts.removeValue(forKey: accountID)
        lastActivityKey.removeValue(forKey: accountID)
        restoredFingerprints.removeValue(forKey: accountID)
        lastBannerHint.removeValue(forKey: accountID)
        notifiedCounts.removeValue(forKey: accountID)
        countOnlyNotified.removeValue(forKey: accountID)
        recentLines.removeValue(forKey: accountID)
    }

    /// Badge always updates. Activity-map recipes seed without banner; others on count↑.
    func applyProbe(_ snapshot: UnreadSnapshot?, for accountID: UUID) {
        guard let snapshot else { return }
        let previous = count(for: accountID)
        let muted = accountStore.account(id: accountID)?.isMuted ?? true
        guard let account = accountStore.account(id: accountID) else { return }

        rememberHint(from: snapshot, accountID: accountID)

        // Empty activityKey + count>0 = incomplete list scrape. Do not seed ""
        // (blocks banners forever) — fall through to count↑ instead.
        if let activityKey = snapshot.activityKey, !activityKey.isEmpty {
            applyActivityPath(
                snapshot: snapshot,
                activityKey: activityKey,
                previous: previous,
                muted: muted,
                account: account,
                accountID: accountID
            )
            return
        }

        if let key = snapshot.activityKey, key.isEmpty, snapshot.count > 0 {
            AccountWebViewManager.appendSharedDebugLog(
                "activity incomplete → count path \(account.shortLabel) count=\(snapshot.count)"
            )
        }

        applyCountPath(
            snapshot: snapshot,
            previous: previous,
            muted: muted,
            account: account,
            accountID: accountID
        )
    }

    private func applyActivityPath(
        snapshot: UnreadSnapshot,
        activityKey: String,
        previous: Int,
        muted: Bool,
        account: Account,
        accountID: UUID
    ) {
        let previousActivity = lastActivityKey[accountID]
        let incomplete = UnreadNotifyPolicy.isIncompleteActivityMap(
            previous: previousActivity,
            next: activityKey,
            unreadCount: snapshot.count,
            restoredLineCount: restoredFingerprints[accountID]?.lineCount ?? 0
        )
        let priorNotified = notifiedCounts[accountID] ?? previous
        _ = setCount(snapshot.count, for: accountID)
        onCountsChanged?()

        let keyForBaseline: String
        if incomplete, let previousActivity {
            keyForBaseline = UnreadNotifyPolicy.mergeActivityKeys(
                previous: previousActivity,
                next: activityKey
            )
            AccountWebViewManager.appendSharedDebugLog(
                "activity incomplete keep baseline \(account.shortLabel) mapped=\(UnreadNotifyPolicy.activityLineCount(activityKey)) unread=\(snapshot.count)"
            )
        } else {
            keyForBaseline = activityKey
        }
        var added = UnreadNotifyPolicy.addedActivityLines(
            previous: previousActivity,
            next: activityKey
        )
        let salt = account.profileID.uuidString
        if let restored = restoredFingerprints[accountID] {
            added.removeAll { restored.knows($0, salt: salt) }
            if !incomplete { restoredFingerprints[accountID] = nil }
        }
        let recent = recentLines[accountID] ?? .empty
        let reappeared = added.filter { recent.knows($0, salt: salt) }
        added.removeAll { recent.knows($0, salt: salt) }
        let announced = countOnlyNotified[accountID]
        let hasPendingWeak = pendingWeakNotifyTasks[accountID] != nil
        let decision = UnreadNotifyPolicy.activityNotifyDecision(
            isMuted: muted,
            previousActivity: previousActivity,
            addedLines: added,
            unreadCount: snapshot.count,
            priorNotified: priorNotified,
            previousBadgeCount: previous,
            hasPendingWeak: hasPendingWeak,
            reappearedLineCount: reappeared.count,
            countOnlyNotified: announced
        )
        if decision == .silent, !muted {
            if let announced, !added.isEmpty {
                AccountWebViewManager.appendSharedDebugLog(
                    "notify skipped (count-only banner covered \(announced)) \(account.shortLabel) lines=\(added.count)"
                )
            } else if !reappeared.isEmpty {
                AccountWebViewManager.appendSharedDebugLog(
                    "notify skipped (known lines back) \(account.shortLabel) lines=\(reappeared.count)"
                )
            }
        }
        recentLines[accountID] = recent.remembering(activityKey, salt: salt)
        if !incomplete { countOnlyNotified[accountID] = nil }
        rememberBaseline(
            count: snapshot.count,
            activityKey: UnreadNotifyPolicy.compactActivityKey(keyForBaseline),
            for: accountID
        )

        switch decision {
        case .focus:
            let focus = added.first.map(UnreadNotifyPolicy.parseActivityLine)
            // Focus line carries the new activity; id\\tsender=preview parses to real sender.
            let banner = enrichedBanner(
                count: 1,
                sender: focus?.sender ?? snapshot.sender,
                preview: focus?.preview ?? snapshot.preview,
                accountID: accountID
            )
            AccountWebViewManager.appendSharedDebugLog(
                "notify focus ← lines=\(added.count) hasIdentity=\(banner.sender != nil || banner.preview != nil)"
            )
            enqueueBanner(account: account, snapshot: banner)

        case .scheduleWeak:
            let banner = enrichedBanner(
                count: max(1, snapshot.count - priorNotified),
                sender: snapshot.sender,
                preview: snapshot.preview,
                accountID: accountID
            )
            scheduleWeakCountNotify(
                account: account,
                accountID: accountID,
                baseline: priorNotified,
                nextCount: snapshot.count,
                banner: banner
            )

        case .keepPendingWeak:
            let reason = UnreadNotifyPolicy.shouldNotify(
                previous: priorNotified,
                next: snapshot.count,
                isMuted: muted
            ) ? "count↑ no new lines" : "incomplete activity"
            AccountWebViewManager.appendSharedDebugLog(
                "notify deferred kept (\(reason)) \(account.shortLabel)"
            )

        case .silent:
            // No banner — drop any deferred weak (false title bump, enrichment-only, muted).
            cancelPendingWeakNotify(accountID)
        }
    }

    private func applyCountPath(
        snapshot: UnreadSnapshot,
        previous: Int,
        muted: Bool,
        account: Account,
        accountID: UUID
    ) {
        // Untrusted zero (no activityKey) — keep badge + activity baseline.
        if snapshot.count == 0, previous > 0, snapshot.activityKey == nil {
            AccountWebViewManager.appendSharedDebugLog(
                "probe zero ignored \(account.shortLabel) keep=\(previous)"
            )
            return
        }

        _ = setCount(snapshot.count, for: accountID)
        onCountsChanged?()

        countOnlyNotified[accountID] = UnreadNotifyPolicy.countOnlyNotified(
            countOnlyNotified[accountID],
            afterCount: snapshot.count
        )
        let baseline = notifiedCounts[accountID] ?? previous
        let wantBanner = UnreadNotifyPolicy.shouldNotify(
            previous: baseline,
            next: snapshot.count,
            isMuted: muted
        )

        if snapshot.count == 0 {
            lastBannerHint[accountID] = nil
            if snapshot.activityKey != nil { recentLines[accountID] = nil }
            // Trusted zero (`activityKey` present, often "") must become known-empty `""`,
            // not `nil`. Wiping to nil made the next unread look like a first seed (no
            // banner) until a later remount — common after leave-tab focus fake + warm
            // zero probes. Stay `nil` only while still cold (never mapped).
            if snapshot.activityKey != nil,
               lastActivityKey[accountID] != nil || previous > 0
            {
                lastActivityKey[accountID] = ""
                restoredFingerprints[accountID] = nil
            }
        }
        // Do not wipe lastActivityKey on title-only count probes — list return
        // must still diff against the last known map.
        rememberBaseline(
            count: snapshot.count,
            activityKey: lastActivityKey[accountID],
            for: accountID
        )

        guard wantBanner else {
            if muted, snapshot.count > baseline {
                AccountWebViewManager.appendSharedDebugLog(
                    "notify skipped (muted) \(accountID.uuidString) \(baseline)→\(snapshot.count)"
                )
            }
            return
        }
        let delta = max(1, snapshot.count - baseline)
        let banner = enrichedBanner(
            count: delta,
            sender: snapshot.sender,
            preview: snapshot.preview,
            accountID: accountID
        )
        // Title/nav often ticks before the list map. Await activity briefly;
        // if none arrives (off-list), still deliver the weak banner.
        let hasIdentity = banner.sender != nil || banner.preview != nil
        if !hasIdentity, lastActivityKey[accountID] != nil {
            scheduleWeakCountNotify(
                account: account,
                accountID: accountID,
                baseline: baseline,
                nextCount: snapshot.count,
                banner: banner
            )
            return
        }
        AccountWebViewManager.appendSharedDebugLog(
            "notify count↑ \(account.shortLabel) \(baseline)→\(snapshot.count) hasIdentity=\(hasIdentity)"
        )
        enqueueCountOnlyBanner(account: account, count: snapshot.count, snapshot: banner)
    }

    private func scheduleWeakCountNotify(
        account: Account,
        accountID: UUID,
        baseline: Int,
        nextCount: Int,
        banner: UnreadSnapshot
    ) {
        cancelPendingWeakNotify(accountID)
        AccountWebViewManager.appendSharedDebugLog(
            "notify deferred (await activity) \(account.shortLabel) \(baseline)→\(nextCount)"
        )
        let wait = weakCountAwaitNanoseconds
        pendingWeakNotifyTasks[accountID] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: wait)
            guard let self, !Task.isCancelled else { return }
            self.pendingWeakNotifyTasks[accountID] = nil
            AccountWebViewManager.appendSharedDebugLog(
                "notify count↑ (after await) \(account.shortLabel) \(baseline)→\(nextCount)"
            )
            self.enqueueCountOnlyBanner(account: account, count: nextCount, snapshot: banner)
        }
    }

    private func cancelPendingWeakNotify(_ accountID: UUID) {
        pendingWeakNotifyTasks[accountID]?.cancel()
        pendingWeakNotifyTasks[accountID] = nil
    }

    /// Wait for scheduled weak count↑ tasks (unit tests).
    func flushPendingWeakNotifiesForTesting() async {
        let tasks = Array(pendingWeakNotifyTasks.values)
        for task in tasks {
            await task.value
        }
    }

    private func enqueueBanner(account: Account, snapshot: UnreadSnapshot) {
        cancelPendingWeakNotify(account.id)
        bannersEnqueued += 1
        notificationQueue?.enqueue(account: account, snapshot: snapshot)
    }

    /// A banner without activity lines: the next map for this count is the same news.
    private func enqueueCountOnlyBanner(account: Account, count: Int, snapshot: UnreadSnapshot) {
        countOnlyNotified[account.id] = count
        enqueueBanner(account: account, snapshot: snapshot)
        syncAccount(account.id)
    }

    private func rememberBaseline(count: Int, activityKey: String?, for accountID: UUID) {
        notifiedCounts[accountID] = max(0, count)
        if let activityKey {
            lastActivityKey[accountID] = activityKey
        }
        syncAccount(accountID)
    }

    private func rememberHint(from snapshot: UnreadSnapshot, accountID: UUID) {
        // Only trust mapped activity (inbox/list scrape). Title/subject of an open
        // mail or empty off-list probes are not "the new unread".
        guard let key = snapshot.activityKey, !key.isEmpty else { return }
        guard snapshot.sender != nil || snapshot.preview != nil else { return }
        lastBannerHint[accountID] = (snapshot.sender, snapshot.preview)
    }

    private func enrichedBanner(
        count: Int,
        sender: String?,
        preview: String?,
        accountID: UUID
    ) -> UnreadSnapshot {
        let resolved = UnreadNotifyPolicy.resolveBannerFields(
            sender: sender,
            preview: preview,
            hint: lastBannerHint[accountID]
        )
        if resolved.sender != nil || resolved.preview != nil {
            lastBannerHint[accountID] = resolved
        }
        return UnreadSnapshot(
            count: count,
            sender: resolved.sender,
            preview: resolved.preview
        )
    }

    func globalTotal() -> Int {
        counts.values.reduce(0, +)
    }

    private func syncAccount(_ accountID: UUID) {
        guard var account = accountStore.account(id: accountID) else { return }
        let unread = count(for: accountID)
        let notified = notifiedCounts[accountID] ?? unread
        let activityKey = persistedActivityKey(for: account)
        let announced = countOnlyNotified[accountID]
        let recent = recentLines[accountID].flatMap { $0.isEmpty ? nil : $0.stored }
        guard account.unreadCount != unread
            || account.notifiedUnreadCount != notified
            || account.notifiedActivityKey != activityKey
            || account.countOnlyNotified != announced
            || account.recentActivityKey != recent
        else { return }
        account.unreadCount = unread
        account.notifiedUnreadCount = notified
        account.notifiedActivityKey = activityKey
        account.countOnlyNotified = announced
        account.recentActivityKey = recent
        try? accountStore.update(account)
    }

    /// Never text: a salted fingerprint of the baseline, or `""` for known-empty.
    private func persistedActivityKey(for account: Account) -> String? {
        guard let readable = lastActivityKey[account.id] else { return nil }
        let restored = restoredFingerprints[account.id]
        if readable.isEmpty, restored == nil { return "" }
        return ActivityFingerprint(activityKey: readable, salt: account.profileID.uuidString)
            .merging(restored ?? .empty)
            .stored
    }
}
