import Foundation
@preconcurrency import UserNotifications

/// Serial delivery so multi-service bursts don't pile on top of each other.
@MainActor
final class NotificationQueue {
    private let notifications: NotificationCoordinator
    private var pending: [Item] = []
    private var isDraining = false
    var delayBetween: Duration = .milliseconds(600)

    struct Item {
        let account: Account
        let snapshot: UnreadSnapshot
    }

    init(notifications: NotificationCoordinator) {
        self.notifications = notifications
    }

    func enqueue(account: Account, snapshot: UnreadSnapshot) {
        pending.append(Item(account: account, snapshot: snapshot))
        drain()
    }

    private func drain() {
        guard !isDraining else { return }
        isDraining = true
        Task { @MainActor in
            while !pending.isEmpty {
                let item = pending.removeFirst()
                await notifications.sendUnreadNotification(for: item.account, snapshot: item.snapshot)
                if !pending.isEmpty {
                    try? await Task.sleep(for: delayBetween)
                }
            }
            isDraining = false
        }
    }
}
