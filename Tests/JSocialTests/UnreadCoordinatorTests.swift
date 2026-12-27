import Foundation
import Testing
@testable import JSocial

@Suite("UnreadCoordinator")
@MainActor
struct UnreadCoordinatorTests {
    @Test
    func rejectsNegativeValues() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        let unread = UnreadCoordinator(accountStore: store)
        let id = store.accounts[0].id

        #expect(unread.setCount(-1, for: id) == false)
        #expect(unread.count(for: id) == 0)
    }

    @Test
    func globalTotal() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        let unread = UnreadCoordinator(accountStore: store)
        let a = store.accounts.first { $0.shortLabel == "Client A" }!.id
        let b = store.accounts.first { $0.shortLabel == "Client B" }!.id
        let w = store.accounts.first { $0.shortLabel == "Bookings" }!.id

        #expect(unread.setCount(2, for: a))
        #expect(unread.setCount(3, for: b))
        #expect(unread.setCount(4, for: w))

        #expect(unread.globalTotal() == 9)
    }

    @Test
    func applyProbeUpdatesCount() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = true
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)
        var changed = 0
        unread.onCountsChanged = { changed += 1 }

        unread.applyProbe(
            UnreadSnapshot(count: 2, sender: "Ada", preview: "Hi"),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 2)
        #expect(changed == 1)
    }

    @Test
    func syncSkipsStoreWriteWhenUnchanged() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        let unread = UnreadCoordinator(accountStore: store)
        let id = store.accounts[0].id

        #expect(unread.setCount(3, for: id))
        let first = try #require(store.account(id: id)).updatedAt
        #expect(first != .distantPast)
        Thread.sleep(forTimeInterval: 0.01)
        _ = unread.setCount(3, for: id)
        #expect(try #require(store.account(id: id)).updatedAt == first)

        Thread.sleep(forTimeInterval: 0.01)
        #expect(unread.setCount(4, for: id))
        let changed = try #require(store.account(id: id))
        #expect(changed.unreadCount == 4)
        #expect(changed.updatedAt > first)
    }

    @Test
    func applyProbeIgnoresNilSnapshot() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        let unread = UnreadCoordinator(accountStore: store)
        let id = store.accounts[0].id
        #expect(unread.setCount(3, for: id))
        unread.applyProbe(nil, for: id)
        #expect(unread.count(for: id) == 3)
    }

    /// Empty activityKey + count>0 must not seed forever (old WA bug) — uses count↑.
    @Test
    func emptyActivityKeyWithUnreadUsesCountPath() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = true
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(
            UnreadSnapshot(count: 2, sender: nil, preview: nil, activityKey: ""),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 2)

        unread.applyProbe(
            UnreadSnapshot(count: 3, sender: "Ada", preview: "Hi", activityKey: ""),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 3)
    }

    @Test
    func activityMapSeedsWithoutBlockingLaterLines() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = true
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 1)

        unread.applyProbe(
            UnreadSnapshot(
                count: 2,
                sender: "Bob",
                preview: "Yo",
                activityKey: "Ada=Hi\nBob=Yo"
            ),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 2)
    }

    @Test
    func omittedActivityKeyAllowsCountIncrease() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = true
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Meet at 3"),
            for: account.id
        )
        unread.applyProbe(
            UnreadSnapshot(count: 2),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 2)
    }

    @Test
    func bannerBodyUsesPreviewWhenPresent() {
        let withPreview = UnreadSnapshot(count: 1, sender: "Ada", preview: "Can we meet?")
        #expect(withPreview.notificationBody == "Ada: Can we meet?")
        let countOnly = UnreadSnapshot(count: 1)
        #expect(countOnly.notificationBody == "1 new message")
        let titleSubject = UnreadSnapshot(count: 2, sender: nil, preview: "A new event has been submitted")
        #expect(titleSubject.notificationBody == "New activity: A new event has been submitted")
    }

    @Test
    func restartWithPersistedActivityBaselineDoesNotBanner() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        account.unreadCount = 1
        account.notifiedUnreadCount = 1
        account.notifiedActivityKey = "Ada=Hi"
        try store.update(account)

        let unread = UnreadCoordinator(accountStore: store)
        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)
        #expect(unread.count(for: account.id) == 1)
    }

    @Test
    func restartWithPersistedCountBaselineDoesNotBanner() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        account.unreadCount = 3
        account.notifiedUnreadCount = 3
        try store.update(account)

        let unread = UnreadCoordinator(accountStore: store)
        unread.applyProbe(UnreadSnapshot(count: 3), for: account.id)
        #expect(unread.bannersEnqueued == 0)

        unread.applyProbe(UnreadSnapshot(count: 4, sender: "Ada", preview: "New"), for: account.id)
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func untrustedZeroKeepsBadgeAndActivityBaseline() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        unread.applyProbe(UnreadSnapshot(count: 0), for: account.id)
        #expect(unread.count(for: account.id) == 1)

        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)
    }

    @Test
    func trustedEmptyActivityClearsBadge() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(
            UnreadSnapshot(count: 2, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        unread.applyProbe(UnreadSnapshot(count: 0, activityKey: ""), for: account.id)
        #expect(unread.count(for: account.id) == 0)
        #expect(unread.bannersEnqueued == 0)
    }

    /// After a trusted zero, the next activity line must banner — not silent first-seed.
    /// Repro: leave-tab WA zero probes wiped the activity baseline to nil; unread while
    /// backgrounded only notified when the tab was opened again (second map change).
    @Test
    func trustedZeroThenNewActivityBanners() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)

        unread.applyProbe(UnreadSnapshot(count: 0, activityKey: ""), for: account.id)
        #expect(unread.count(for: account.id) == 0)

        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Bob", preview: "Yo", activityKey: "Bob=Yo"),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 1)
        #expect(unread.bannersEnqueued == 1)
    }

    /// Cold account: first activity map still seeds silently (no false launch banner).
    @Test
    func coldFirstActivityStillSeedsSilently() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(UnreadSnapshot(count: 0, activityKey: ""), for: account.id)
        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)
        #expect(unread.count(for: account.id) == 1)
    }

    /// Title count↑ then list activity must not double-banner the same mail.
    @Test
    func countThenActivityDoesNotDoubleBanner() async throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)
        unread.weakCountAwaitNanoseconds = 50_000_000 // 50ms for test

        // Seed activity map (no banner on first seed).
        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)

        // Title ticks first — count only, no identity → deferred.
        unread.applyProbe(UnreadSnapshot(count: 2), for: account.id)
        #expect(unread.count(for: account.id) == 2)
        #expect(unread.bannersEnqueued == 0)

        // List catch-up — one rich banner; cancels pending weak.
        unread.applyProbe(
            UnreadSnapshot(
                count: 2,
                sender: "me",
                preview: "ka — ka",
                activityKey: "tid9\tme=ka — ka\nAda=Hi"
            ),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 1)

        // Pending weak must not fire later.
        try await Task.sleep(nanoseconds: 80_000_000)
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func weakCountUpFiresAfterAwaitWhenNoActivity() async throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)
        unread.weakCountAwaitNanoseconds = 20_000_000

        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        unread.applyProbe(UnreadSnapshot(count: 2), for: account.id)
        #expect(unread.bannersEnqueued == 0)
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 1)
    }

    /// Title count↑ then incomplete list scrape must not swallow the deferred banner.
    /// Repro: badge rises, pending weak notify is cancelled, added lines empty → no banner.
    @Test
    func incompleteActivityAfterCountUpStillBanners() async throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)
        unread.weakCountAwaitNanoseconds = 50_000_000

        let full = (1...5).map { "tid\($0)\ts\($0)=p\($0)" }.joined(separator: "\n")
        unread.applyProbe(
            UnreadSnapshot(count: 5, sender: "s1", preview: "p1", activityKey: full),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)

        // Title ticks first (new mail) — deferred weak banner.
        unread.applyProbe(UnreadSnapshot(count: 6), for: account.id)
        #expect(unread.count(for: account.id) == 6)
        #expect(unread.bannersEnqueued == 0)

        // Incomplete remount (mapped 2 of 6) — must not cancel without a replacement banner.
        let partial = (1...2).map { "tid\($0)\ts\($0)=p\($0)" }.joined(separator: "\n")
        unread.applyProbe(
            UnreadSnapshot(count: 6, sender: "s1", preview: "p1", activityKey: partial),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 6)

        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 1)
    }

    /// Same activity lines but higher count (e.g. same chat got another unread) must still banner.
    @Test
    func countUpSameActivityLinesStillBanners() async throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)
        unread.weakCountAwaitNanoseconds = 20_000_000

        unread.applyProbe(
            UnreadSnapshot(count: 1, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)

        unread.applyProbe(
            UnreadSnapshot(count: 2, sender: "Ada", preview: "Hi", activityKey: "Ada=Hi"),
            for: account.id
        )
        #expect(unread.count(for: account.id) == 2)
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func weakCountUpStillBannersWithoutActivityMap() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(UnreadSnapshot(count: 1), for: account.id)
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func secondSelfMailWithNewThreadIdNotifies() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        unread.applyProbe(
            UnreadSnapshot(
                count: 1,
                sender: "me",
                preview: "one — a",
                activityKey: "tid1\tme=one — a"
            ),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)

        unread.applyProbe(
            UnreadSnapshot(
                count: 2,
                sender: "me",
                preview: "two — b",
                activityKey: "tid2\tme=two — b\ntid1\tme=one — a"
            ),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func partialThenFullInboxMapDoesNotRenotify() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        let full = (1...8).map { "tid\($0)\ts\($0)=p\($0)" }.joined(separator: "\n")
        unread.applyProbe(
            UnreadSnapshot(count: 8, sender: "s1", preview: "p1", activityKey: full),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)

        // Incomplete remount after Starred/Sent (mapped 3 of 8).
        let partial = (1...3).map { "tid\($0)\ts\($0)=p\($0)" }.joined(separator: "\n")
        unread.applyProbe(
            UnreadSnapshot(count: 8, sender: "s1", preview: "p1", activityKey: partial),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)

        // Full list again — must not treat recovered ids as new.
        unread.applyProbe(
            UnreadSnapshot(count: 8, sender: "s1", preview: "p1", activityKey: full),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)
    }

    @Test
    func truncatedBaselineExpansionDoesNotRenotify() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        try store.update(account)
        let unread = UnreadCoordinator(accountStore: store)

        // Long previews used to blow the 2000-char cap and drop later ids.
        let long = String(repeating: "x", count: 180)
        let full = (1...12).map { "tid\($0)\ts\($0)=\(long)" }.joined(separator: "\n")
        unread.applyProbe(
            UnreadSnapshot(count: 12, sender: "s1", preview: long, activityKey: full),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)

        // Remount / reorder — same identities, compacted — must not renotify.
        let shuffled = (1...12).reversed().map { "tid\($0)\ts\($0)=\(long)" }.joined(separator: "\n")
        unread.applyProbe(
            UnreadSnapshot(count: 12, sender: "s12", preview: long, activityKey: shuffled),
            for: account.id
        )
        #expect(unread.bannersEnqueued == 0)
    }

    // MARK: Saved baseline is a fingerprint

    @MainActor
    private struct Fixture {
        let dir: URL
        let store: AccountStore
        let id: UUID

        var fileText: String {
            get throws {
                try String(contentsOf: dir.appendingPathComponent("accounts.json"), encoding: .utf8)
            }
        }

        var storedKey: String? { store.account(id: id)?.notifiedActivityKey }

        func restart() -> UnreadCoordinator {
            UnreadCoordinator(accountStore: store)
        }
    }

    private func makeFixture(legacyKey: String? = nil) throws -> Fixture {
        let dir = try TestSupport.temporaryDirectory()
        let store = try TestSupport.storeWithSampleAccounts(fileURL: dir.appendingPathComponent("accounts.json"))
        var account = store.accounts[0]
        account.isMuted = false
        account.notifiedActivityKey = legacyKey
        try store.update(account)
        return Fixture(dir: dir, store: store, id: account.id)
    }

    private func probe(
        _ unread: UnreadCoordinator,
        _ id: UUID,
        count: Int,
        key: String
    ) {
        unread.applyProbe(
            UnreadSnapshot(count: count, sender: "x", preview: "y", activityKey: key),
            for: id
        )
    }

    @Test
    func savedBaselineHoldsNoSenderOrPreviewText() throws {
        let f = try makeFixture()
        let unread = f.restart()
        probe(unread, f.id, count: 2, key: "tid1\tZorblax=Quuxwhistle secret\nPlimth=Frobnicate it")

        let key = try #require(f.storedKey)
        #expect(key.hasPrefix("fp1"))
        let text = try f.fileText
        for needle in ["Zorblax", "Quuxwhistle", "Plimth", "Frobnicate"] {
            #expect(!text.contains(needle))
        }
    }

    @Test
    func sameLinesAfterRestartDoNotBanner() throws {
        let f = try makeFixture()
        let key = "Ada=Hi\nBob=Yo"
        probe(f.restart(), f.id, count: 2, key: key)

        let unread = f.restart()
        probe(unread, f.id, count: 2, key: key)
        #expect(unread.bannersEnqueued == 0)
    }

    @Test
    func newChatAfterRestartBanners() throws {
        let f = try makeFixture()
        probe(f.restart(), f.id, count: 1, key: "Ada=Hi")

        let unread = f.restart()
        probe(unread, f.id, count: 2, key: "Cara=Hey\nAda=Hi")
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func longerDifferentPreviewFromSameSenderBannersAfterRestart() throws {
        let f = try makeFixture()
        probe(f.restart(), f.id, count: 1, key: "Ada=Hi")

        let unread = f.restart()
        probe(unread, f.id, count: 1, key: "Ada=Totally new message")
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func previewThatOnlyExtendsOldOneDoesNotBannerAfterRestart() throws {
        let f = try makeFixture()
        probe(f.restart(), f.id, count: 1, key: "Ada=Hi")

        let unread = f.restart()
        probe(unread, f.id, count: 1, key: "Ada=Hi — and the rest of it")
        #expect(unread.bannersEnqueued == 0)
    }

    @Test
    func sameIdWithChangedPreviewDoesNotBannerAfterRestart() throws {
        let f = try makeFixture()
        probe(f.restart(), f.id, count: 1, key: "tid1\tAda=Subject — one")

        let unread = f.restart()
        probe(unread, f.id, count: 1, key: "tid1\tAda=Quite another subject line")
        #expect(unread.bannersEnqueued == 0)
    }

    @Test
    func incompleteMapRightAfterRestartThenFullMapDoesNotBanner() throws {
        let f = try makeFixture()
        let full = (1...8).map { "tid\($0)\ts\($0)=p\($0)" }.joined(separator: "\n")
        probe(f.restart(), f.id, count: 8, key: full)

        let unread = f.restart()
        let partial = (1...3).map { "tid\($0)\ts\($0)=p\($0)" }.joined(separator: "\n")
        probe(unread, f.id, count: 8, key: partial)
        #expect(unread.bannersEnqueued == 0)
        let afterPartial = try #require(f.storedKey)
        #expect(afterPartial.split(separator: "\n").count == 9)

        probe(unread, f.id, count: 8, key: full)
        #expect(unread.bannersEnqueued == 0)
    }

    @Test
    func trustedZeroAfterRestartThenNewLineBanners() throws {
        let f = try makeFixture()
        probe(f.restart(), f.id, count: 1, key: "Ada=Hi")

        let unread = f.restart()
        unread.applyProbe(UnreadSnapshot(count: 0, activityKey: ""), for: f.id)
        #expect(f.storedKey == "")

        probe(unread, f.id, count: 1, key: "Ada=Hi")
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func legacyReadableBaselineIsRewrittenAsFingerprintAtLaunch() throws {
        let f = try makeFixture(legacyKey: "Ada=Hi\nBob=Yo")
        let unread = f.restart()

        #expect(try #require(f.storedKey).hasPrefix("fp1"))
        let text = try f.fileText
        #expect(!text.contains("Ada"))
        #expect(!text.contains("Bob"))

        probe(unread, f.id, count: 2, key: "Ada=Hi\nBob=Yo")
        #expect(unread.bannersEnqueued == 0)
    }

    // MARK: Each message is announced once

    /// Seen live: a title-only count banner, then after a restart the first chat list
    /// for the same message bannered again.
    @Test
    func countOnlyBannerThenListAfterRestartDoesNotBannerAgain() async throws {
        let f = try makeFixture()
        let first = f.restart()
        first.weakCountAwaitNanoseconds = 0
        probe(first, f.id, count: 1, key: "Ada=Hi")
        first.applyProbe(UnreadSnapshot(count: 0, activityKey: ""), for: f.id)

        first.applyProbe(UnreadSnapshot(count: 1), for: f.id)
        await first.flushPendingWeakNotifiesForTesting()
        #expect(first.bannersEnqueued == 1)

        let second = f.restart()
        probe(second, f.id, count: 1, key: "Cara=Hey")
        #expect(second.bannersEnqueued == 0)
    }

    @Test
    func countOnlyBannerThenLateListDoesNotBannerAgain() async throws {
        let f = try makeFixture()
        let unread = f.restart()
        unread.weakCountAwaitNanoseconds = 0
        probe(unread, f.id, count: 1, key: "Ada=Hi")

        unread.applyProbe(UnreadSnapshot(count: 2), for: f.id)
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 1)

        probe(unread, f.id, count: 2, key: "Cara=Hey\nAda=Hi")
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 1)

        probe(unread, f.id, count: 3, key: "Dan=New\nCara=Hey\nAda=Hi")
        #expect(unread.bannersEnqueued == 2)
    }

    @Test
    func countOnlyBannerThenListWithMoreUnreadBannersOnce() async throws {
        let f = try makeFixture()
        let unread = f.restart()
        unread.weakCountAwaitNanoseconds = 0
        probe(unread, f.id, count: 1, key: "Ada=Hi")
        unread.applyProbe(UnreadSnapshot(count: 0, activityKey: ""), for: f.id)

        unread.applyProbe(UnreadSnapshot(count: 1), for: f.id)
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 1)

        probe(unread, f.id, count: 2, key: "Dan=Later\nCara=Hey")
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 2)
    }

    @Test
    func rowScrollingOutAndBackDoesNotBanner() async throws {
        let f = try makeFixture()
        let unread = f.restart()
        unread.weakCountAwaitNanoseconds = 0
        probe(unread, f.id, count: 2, key: "Ada=Hi\nBob=Yo")
        probe(unread, f.id, count: 1, key: "Bob=Yo")
        probe(unread, f.id, count: 2, key: "Ada=Hi\nBob=Yo")
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 0)
    }

    @Test
    func rowComingBackAfterRestartDoesNotBanner() async throws {
        let f = try makeFixture()
        let first = f.restart()
        probe(first, f.id, count: 2, key: "Ada=Hi\nBob=Yo")
        probe(first, f.id, count: 1, key: "Bob=Yo")

        let second = f.restart()
        second.weakCountAwaitNanoseconds = 0
        probe(second, f.id, count: 2, key: "Ada=Hi\nBob=Yo")
        await second.flushPendingWeakNotifiesForTesting()
        #expect(second.bannersEnqueued == 0)
    }

    /// The first look at a list the probe never saw is new to it; going back and
    /// forth afterwards is not.
    @Test
    func listSwitchingBackAndForthBannersOnlyOnce() async throws {
        let f = try makeFixture()
        let unread = f.restart()
        unread.weakCountAwaitNanoseconds = 0
        let inbox = "tid1\tAda=Invoice — due\ntid2\tBob=Lunch — today"
        let other = "tid7\tShop=Sale — now\ntid8\tNews=Weekly — read"
        probe(unread, f.id, count: 2, key: inbox)
        probe(unread, f.id, count: 2, key: other)
        #expect(unread.bannersEnqueued == 1)
        probe(unread, f.id, count: 2, key: inbox)
        probe(unread, f.id, count: 2, key: other)
        probe(unread, f.id, count: 1, key: "tid2\tBob=Lunch — today")
        probe(unread, f.id, count: 2, key: inbox)
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func sameChatWithNewMessageStillBanners() throws {
        let f = try makeFixture()
        let unread = f.restart()
        probe(unread, f.id, count: 1, key: "Ada=Hi")
        probe(unread, f.id, count: 0, key: "")
        probe(unread, f.id, count: 1, key: "Bob=Yo")
        #expect(unread.bannersEnqueued == 1)
        probe(unread, f.id, count: 2, key: "Ada=Are you there?\nBob=Yo")
        #expect(unread.bannersEnqueued == 2)
    }

    /// Accepted limit: until the account reaches zero unread, a line already seen is
    /// not news, so the identical text sent again by the same chat stays silent.
    @Test
    func partlyReadChatReturningWithSameTextIsSilent() async throws {
        let f = try makeFixture()
        let unread = f.restart()
        unread.weakCountAwaitNanoseconds = 0
        probe(unread, f.id, count: 2, key: "Ada=ok\nBob=Yo")
        probe(unread, f.id, count: 1, key: "Bob=Yo")
        probe(unread, f.id, count: 2, key: "Ada=ok\nBob=Yo")
        await unread.flushPendingWeakNotifiesForTesting()
        #expect(unread.bannersEnqueued == 0)
    }

    @Test
    func savedBaselineFromBeforeRecentMemoryStillLoads() throws {
        let f = try makeFixture()
        var account = try #require(f.store.account(id: f.id))
        account.notifiedUnreadCount = 2
        account.unreadCount = 2
        account.notifiedActivityKey = ActivityFingerprint(
            activityKey: "Ada=Hi\nBob=Yo",
            salt: account.profileID.uuidString
        ).stored
        try f.store.update(account)
        let text = try f.fileText
        #expect(!text.contains("recentActivityKey"))
        #expect(!text.contains("countOnlyNotified"))

        let reloaded = try AccountStore(
            fileURL: f.dir.appendingPathComponent("accounts.json"),
            fileManager: TestSupport.IsolatedAppSupportFileManager(root: f.dir)
        )
        let unread = UnreadCoordinator(accountStore: reloaded)
        probe(unread, f.id, count: 2, key: "Ada=Hi\nBob=Yo")
        #expect(unread.bannersEnqueued == 0)
        probe(unread, f.id, count: 3, key: "Cara=Hey\nAda=Hi\nBob=Yo")
        #expect(unread.bannersEnqueued == 1)
    }

    @Test
    func knownEmptyBaselineStaysEmptyString() throws {
        let f = try makeFixture()
        let unread = f.restart()
        probe(unread, f.id, count: 1, key: "Ada=Hi")
        unread.applyProbe(UnreadSnapshot(count: 0, activityKey: ""), for: f.id)
        #expect(f.storedKey == "")
    }
}

@Suite("DockBadgeCoordinator")
struct DockBadgeCoordinatorTests {
    @Test
    func badgeLabelBlankAtZero() {
        #expect(DockBadgeCoordinator.badgeLabel(for: 0) == nil)
        #expect(DockBadgeCoordinator.badgeLabel(for: -1) == nil)
        #expect(DockBadgeCoordinator.badgeLabel(for: 7) == "7")
    }
}

@Suite("NotificationBannerTitle")
struct NotificationBannerTitleTests {
    @Test
    func usesServiceAndShortLabel() {
        let account = Account(
            recipeID: RecipeID.whatsApp,
            shortLabel: "Bookings",
            defaultURL: URL(string: "https://web.whatsapp.com/")!
        )
        #expect(NotificationCoordinator.bannerTitle(for: account) == "WhatsApp — Bookings")
        #expect(account.title() == "WhatsApp — Bookings")
    }
}

@Suite("NotificationForegroundPresentation")
struct NotificationForegroundPresentationTests {
    @Test
    func viewingAccountIsSoundOnly() {
        let id = UUID()
        let opts = NotificationCoordinator.foregroundPresentation(
            category: NotificationCoordinator.unreadCategoryID,
            accountID: id,
            viewingAccountID: id
        )
        #expect(opts.contains(.sound))
        #expect(!opts.contains(.banner))
    }

    @Test
    func otherAccountGetsBannerAndSound() {
        let opts = NotificationCoordinator.foregroundPresentation(
            category: NotificationCoordinator.unreadCategoryID,
            accountID: UUID(),
            viewingAccountID: UUID()
        )
        #expect(opts.contains(.sound))
        #expect(opts.contains(.banner))
    }
}
