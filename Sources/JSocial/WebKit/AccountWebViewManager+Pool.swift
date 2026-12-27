import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    /// Drop smartWarm slots off screen past their idle cool (keeps selected + alwaysWarm).
    func evictIdleSmartAccounts(now: Date = Date()) {
        let accounts = Dictionary(uniqueKeysWithValues: accountStore.accounts.map { ($0.id, $0) })
        let victims = WebViewWarmPool.idleCoolVictims(
            idleSince: slots.mapValues(\.idleSince),
            accounts: accounts,
            activeAccountID: activeAccountID,
            now: now
        )
        for id in victims {
            persistURL(for: id)
            removeSlot(accountID: id)
            AccountWebViewManager.appendSharedDebugLog("idle cool evict \(id.uuidString)")
        }
    }

    func applyLeavePolicy(for accountID: UUID) {
        if var slot = slots[accountID] {
            slot.idleSince = Date()
            slots[accountID] = slot
        }
        persistURL(for: accountID)
        applyLeaveOpenConversation(accountID: accountID)

        if accountStore.account(id: accountID)?.keepAlivePolicy == .scheduledCheck {
            removeSlot(accountID: accountID)
        } else {
            if let webView = slots[accountID]?.webView {
                parkSlotWebView(webView)
            }
            // Already settled on first park load — re-freeze without a second nudge.
            suspendSlot(accountID: accountID)
        }
    }

    func enforceCapacity(protecting protectedID: UUID) {
        let accessTimes = slots.mapValues(\.lastAccessedAt)
        var policies: [UUID: AccountKeepAlivePolicy] = [:]
        for id in slots.keys {
            policies[id] = accountStore.account(id: id)?.keepAlivePolicy ?? .smartWarm
        }

        let victims = WebViewWarmPool.evictionOrder(
            slotAccessTimes: accessTimes,
            policies: policies,
            ephemeralIDs: Set(slots.filter(\.value.isEphemeral).keys),
            activeAccountID: protectedID,
            capacity: Self.maxWarmSlots
        )
        for victimID in victims {
            persistURL(for: victimID)
            removeSlot(accountID: victimID)
        }
    }

    func touchSlot(accountID: UUID) {
        guard var slot = slots[accountID] else { return }
        slot.lastAccessedAt = Date()
        slots[accountID] = slot
    }
}
