import Foundation
import Testing
@testable import JSocial

@Suite("WebViewWarmPool")
struct WebViewWarmPoolTests {
    @Test
    func noEvictionWhenWithinCapacity() {
        let id = UUID()
        let times = [id: Date()]
        #expect(WebViewWarmPool.evictionOrder(slotAccessTimes: times, policies: [:], ephemeralIDs: [], activeAccountID: id).isEmpty)
    }

    @Test
    func evictsLRUNotActive() {
        let active = UUID()
        let oldest = UUID()
        let middle = UUID()
        let newest = UUID()
        let base = Date(timeIntervalSince1970: 1_000)
        let times: [UUID: Date] = [
            active: base.addingTimeInterval(40),
            oldest: base,
            middle: base.addingTimeInterval(20),
            newest: base.addingTimeInterval(30),
        ]

        let evicted = WebViewWarmPool.evictionOrder(
            slotAccessTimes: times,
            policies: [:],
            ephemeralIDs: [],
            activeAccountID: active,
            capacity: 3
        )
        #expect(evicted == [oldest])
    }

    @Test
    func evictsMultipleWhenOverCapacity() {
        let active = UUID()
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        let base = Date(timeIntervalSince1970: 2_000)
        let times: [UUID: Date] = [
            active: base.addingTimeInterval(50),
            a: base,
            b: base.addingTimeInterval(10),
            c: base.addingTimeInterval(20),
            d: base.addingTimeInterval(30),
        ]

        let evicted = WebViewWarmPool.evictionOrder(
            slotAccessTimes: times,
            policies: [:],
            ephemeralIDs: [],
            activeAccountID: active,
            capacity: 3
        )
        #expect(evicted == [a, b])
    }

    @Test
    func prefersSmartOverAlwaysWarm() {
        let active = UUID()
        let always = UUID()
        let smartOld = UUID()
        let smartNew = UUID()
        let base = Date(timeIntervalSince1970: 3_000)
        let times: [UUID: Date] = [
            active: base.addingTimeInterval(40),
            always: base,
            smartOld: base.addingTimeInterval(10),
            smartNew: base.addingTimeInterval(20),
        ]
        let policies: [UUID: AccountKeepAlivePolicy] = [
            active: .alwaysWarm,
            always: .alwaysWarm,
            smartOld: .smartWarm,
            smartNew: .smartWarm,
        ]

        // Capacity 1 for non-pins: two smart slots → evict one smart; pins never listed.
        let evicted = WebViewWarmPool.evictionOrder(
            slotAccessTimes: times,
            policies: policies,
            ephemeralIDs: [],
            activeAccountID: active,
            capacity: 1
        )
        #expect(evicted == [smartOld])
        #expect(!evicted.contains(always))
    }

    @Test
    func pinsNeverEvictedEvenWhenOnlyPinsExceedCapacity() {
        let active = UUID()
        let pinA = UUID()
        let pinB = UUID()
        let pinC = UUID()
        let base = Date(timeIntervalSince1970: 4_000)
        let times: [UUID: Date] = [
            active: base.addingTimeInterval(30),
            pinA: base,
            pinB: base.addingTimeInterval(10),
            pinC: base.addingTimeInterval(20),
        ]
        let policies: [UUID: AccountKeepAlivePolicy] = [
            active: .alwaysWarm,
            pinA: .alwaysWarm,
            pinB: .alwaysWarm,
            pinC: .alwaysWarm,
        ]

        let evicted = WebViewWarmPool.evictionOrder(
            slotAccessTimes: times,
            policies: policies,
            ephemeralIDs: [],
            activeAccountID: active,
            capacity: 2
        )
        #expect(evicted.isEmpty)
    }

    @Test
    func nonPinsMayFillCapacityWhilePinsAreFreeExtras() {
        let active = UUID()
        let pin = UUID()
        let smartA = UUID()
        let smartB = UUID()
        let smartC = UUID()
        let base = Date(timeIntervalSince1970: 5_000)
        let times: [UUID: Date] = [
            active: base.addingTimeInterval(40),
            pin: base,
            smartA: base.addingTimeInterval(10),
            smartB: base.addingTimeInterval(20),
            smartC: base.addingTimeInterval(30),
        ]
        let policies: [UUID: AccountKeepAlivePolicy] = [
            active: .alwaysWarm,
            pin: .alwaysWarm,
            smartA: .smartWarm,
            smartB: .smartWarm,
            smartC: .smartWarm,
        ]

        // 3 non-pins vs capacity 2 → evict one smart; pin stays.
        let evicted = WebViewWarmPool.evictionOrder(
            slotAccessTimes: times,
            policies: policies,
            ephemeralIDs: [],
            activeAccountID: active,
            capacity: 2
        )
        #expect(evicted == [smartA])
    }

    @Test
    func ephemeralCheckSlotNeverCountsOrPushesOutLoadedTabs() {
        let active = UUID()
        let smartOld = UUID()
        let smartNew = UUID()
        let check = UUID()
        let base = Date(timeIntervalSince1970: 6_000)
        let times: [UUID: Date] = [
            active: base.addingTimeInterval(40),
            smartOld: base,
            smartNew: base.addingTimeInterval(10),
            check: base.addingTimeInterval(50),
        ]
        let policies: [UUID: AccountKeepAlivePolicy] = [
            active: .smartWarm,
            smartOld: .smartWarm,
            smartNew: .smartWarm,
            check: .scheduledCheck,
        ]

        let evicted = WebViewWarmPool.evictionOrder(
            slotAccessTimes: times,
            policies: policies,
            ephemeralIDs: [check],
            activeAccountID: active,
            capacity: 3
        )
        #expect(evicted.isEmpty)
    }

    @Test
    func idleCoolEvictsStaleSmartOnly() {
        let active = UUID()
        let stale = UUID()
        let fresh = UUID()
        let pinned = UUID()
        let now = Date(timeIntervalSince1970: 10_000)
        let accounts = Dictionary(uniqueKeysWithValues: [
            (active, Self.account(active, .smartWarm)),
            (stale, Self.account(stale, .smartWarm)),
            (fresh, Self.account(fresh, .smartWarm)),
            (pinned, Self.account(pinned, .alwaysWarm)),
        ])
        let victims = WebViewWarmPool.idleCoolVictims(
            idleSince: [
                active: now.addingTimeInterval(-10_000),
                stale: now.addingTimeInterval(-400),
                fresh: now.addingTimeInterval(-60),
                pinned: now.addingTimeInterval(-10_000),
            ],
            accounts: accounts,
            activeAccountID: active,
            now: now
        )
        #expect(victims == [stale])
    }

    @Test
    func idleCoolCountsFromLeavingNotFromOpening() {
        let used = UUID()
        let now = Date(timeIntervalSince1970: 10_000)
        var account = Self.account(used, .smartWarm)
        account.lastSelectedAt = now.addingTimeInterval(-10_000)
        let victims = WebViewWarmPool.idleCoolVictims(
            idleSince: [used: now.addingTimeInterval(-30)],
            accounts: [used: account],
            activeAccountID: nil,
            now: now
        )
        #expect(victims.isEmpty)
    }

    private static func account(_ id: UUID, _ policy: AccountKeepAlivePolicy) -> Account {
        Account(
            id: id,
            recipeID: RecipeID.custom,
            shortLabel: "A",
            defaultURL: URL(string: "https://example.com")!,
            keepAlivePolicy: policy,
            idleCoolSeconds: 300
        )
    }

    @Test
    func warmFillOrderPinsThenRecent() {
        let old = Account(
            recipeID: RecipeID.custom,
            shortLabel: "O",
            defaultURL: URL(string: "https://example.com")!,
            sortOrder: 0,
            keepAlivePolicy: .smartWarm,
            lastSelectedAt: Date(timeIntervalSince1970: 100)
        )
        let recent = Account(
            recipeID: RecipeID.custom,
            shortLabel: "R",
            defaultURL: URL(string: "https://example.com")!,
            sortOrder: 1,
            keepAlivePolicy: .smartWarm,
            lastSelectedAt: Date(timeIntervalSince1970: 500)
        )
        let pin = Account(
            recipeID: RecipeID.custom,
            shortLabel: "P",
            defaultURL: URL(string: "https://example.com")!,
            sortOrder: 2,
            keepAlivePolicy: .alwaysWarm,
            lastSelectedAt: Date(timeIntervalSince1970: 50)
        )
        let ordered = WebViewWarmPool.warmFillOrder([old, recent, pin])
        #expect(ordered.map(\.shortLabel) == ["P", "R", "O"])
    }
}
