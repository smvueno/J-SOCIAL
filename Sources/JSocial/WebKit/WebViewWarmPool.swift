import Foundation

/// Pure eviction / priority policy for the warm WebView pool.
enum WebViewWarmPool {
    static let defaultCapacity = 4

    /// Capacity applies to non-`alwaysWarm` slots only. Pins never appear in the eviction list;
    /// they may make total warm count exceed `capacity`. Within non-pins, prefer lower
    /// `evictionPriority` then LRU. Active account is protected.
    static func evictionOrder(
        slotAccessTimes: [UUID: Date],
        policies: [UUID: AccountKeepAlivePolicy],
        activeAccountID: UUID,
        capacity: Int = defaultCapacity
    ) -> [UUID] {
        let nonPinEntries = slotAccessTimes.filter { id, _ in
            policies[id] != .alwaysWarm
        }
        guard nonPinEntries.count > capacity else { return [] }
        let excess = nonPinEntries.count - capacity
        let candidates = nonPinEntries
            .filter { $0.key != activeAccountID }
            .sorted { lhs, rhs in
                let lp = policies[lhs.key]?.evictionPriority ?? 0
                let rp = policies[rhs.key]?.evictionPriority ?? 0
                if lp != rp { return lp < rp }
                return lhs.value < rhs.value
            }
            .map(\.key)
        return Array(candidates.prefix(excess))
    }

    /// Smart-warm tabs unused longer than their idle cool (never active / alwaysWarm).
    static func idleCoolVictims(
        warmIDs: [UUID],
        accounts: [UUID: Account],
        activeAccountID: UUID?,
        now: Date = Date()
    ) -> [UUID] {
        warmIDs.filter { id in
            guard id != activeAccountID,
                  let account = accounts[id],
                  account.keepAlivePolicy == .smartWarm
            else { return false }
            let last = account.lastSelectedAt ?? account.createdAt
            return now.timeIntervalSince(last) >= TimeInterval(account.idleCoolSeconds)
        }
    }

    /// Pin (`alwaysWarm`) first, then most recently selected, then sortOrder.
    static func warmFillOrder(_ accounts: [Account]) -> [Account] {
        accounts.sorted { a, b in
            let ap = a.keepAlivePolicy.evictionPriority
            let bp = b.keepAlivePolicy.evictionPriority
            if ap != bp { return ap > bp }
            let at = a.lastSelectedAt ?? .distantPast
            let bt = b.lastSelectedAt ?? .distantPast
            if at != bt { return at > bt }
            return a.sortOrder < b.sortOrder
        }
    }
}
