import Foundation

/// Pure eviction / priority policy for the warm WebView pool.
enum WebViewWarmPool {
    static let defaultCapacity = 4

    /// Capacity applies to non-`alwaysWarm` slots only. Pins never appear in the eviction list;
    /// they may make total warm count exceed `capacity`. Short-lived check slots (`ephemeralIDs`)
    /// neither count toward the cap nor get listed. Within the rest, prefer lower
    /// `evictionPriority` then LRU. Active account is protected.
    static func evictionOrder(
        slotAccessTimes: [UUID: Date],
        policies: [UUID: AccountKeepAlivePolicy],
        ephemeralIDs: Set<UUID>,
        activeAccountID: UUID,
        capacity: Int = defaultCapacity
    ) -> [UUID] {
        let nonPinEntries = slotAccessTimes.filter { id, _ in
            policies[id] != .alwaysWarm && !ephemeralIDs.contains(id)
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

    /// Smart-warm tabs off screen longer than their idle cool (never active / alwaysWarm).
    /// `idleSince` is when each slot stopped being the one on screen, or was created in the background.
    static func idleCoolVictims(
        idleSince: [UUID: Date],
        accounts: [UUID: Account],
        activeAccountID: UUID?,
        now: Date = Date()
    ) -> [UUID] {
        idleSince.compactMap { id, since in
            guard id != activeAccountID,
                  let account = accounts[id],
                  account.keepAlivePolicy == .smartWarm,
                  now.timeIntervalSince(since) >= TimeInterval(account.idleCoolSeconds)
            else { return nil }
            return id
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
