import AppKit
import Foundation
import os
@preconcurrency import UserNotifications

enum NotificationSendResult: Equatable, Sendable {
    case sent
    case denied
    case notDeterminedFailed
    case error(String)
}

@MainActor
final class NotificationCoordinator: NSObject, UNUserNotificationCenterDelegate {
    nonisolated static let testCategoryID = "jsocial.test"
    nonisolated static let unreadCategoryID = "jsocial.unread"
    nonisolated static let accountIDKey = "accountID"

    /// `nil` = inert (tests): never touches the system notification center.
    private let center: UNUserNotificationCenter?
    private let application: NSApplication
    var onSelectAccount: ((UUID) -> Void)?
    /// Optional debug sink (e.g. unread-debug.log).
    var onDebug: ((String) -> Void)?
    /// Mirrored selected account for foreground banner policy (willPresent is nonisolated).
    private let viewingAccountID = OSAllocatedUnfairLock<UUID?>(initialState: nil)

    init(
        center: UNUserNotificationCenter? = .current(),
        application: NSApplication = .shared
    ) {
        self.center = center
        self.application = application
        super.init()
        center?.delegate = self
    }

    func syncViewingAccount(_ accountID: UUID?) {
        viewingAccountID.withLock { $0 = accountID }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        guard let center else { return .denied }
        return await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        let status = await authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            onDebug?("notifications denied in System Settings")
            return false
        case .notDetermined:
            guard let center else { return false }
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                onDebug?("notifications permission prompt → \(granted ? "granted" : "denied")")
                return granted
            } catch {
                onDebug?("notifications permission error: \(error.localizedDescription)")
                return false
            }
        @unknown default:
            return false
        }
    }

    @discardableResult
    func sendTestNotification(for account: Account) async -> NotificationSendResult {
        let result = await deliver(
            account: account,
            body: "Sample Sender: Hello from J-SOCIAL test notification",
            category: Self.testCategoryID
        )
        if result == .denied || result == .notDeterminedFailed {
            showPermissionHelpAlert()
        }
        return result
    }

    @discardableResult
    func sendUnreadNotification(for account: Account, snapshot: UnreadSnapshot) async -> NotificationSendResult {
        await deliver(
            account: account,
            body: snapshot.notificationBody,
            category: Self.unreadCategoryID
        )
    }

    private func deliver(account: Account, body: String, category: String) async -> NotificationSendResult {
        let granted = await requestAuthorization()
        guard granted else {
            let status = await authorizationStatus()
            return status == .denied ? .denied : .notDeterminedFailed
        }

        let content = UNMutableNotificationContent()
        content.title = Self.bannerTitle(for: account)
        content.body = body
        content.sound = .default
        content.userInfo = [Self.accountIDKey: account.id.uuidString]
        content.categoryIdentifier = category

        let request = UNNotificationRequest(
            identifier: "jsocial-\(category)-\(account.id.uuidString)-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        guard let center else { return .error("no notification center") }
        do {
            try await center.add(request)
            onDebug?("notification sent → \(account.shortLabel)")
            return .sent
        } catch {
            onDebug?("notification add failed: \(error.localizedDescription)")
            return .error(error.localizedDescription)
        }
    }

    /// e.g. "WhatsApp — Bookings" (no separate service subtitle).
    nonisolated static func bannerTitle(
        for account: Account,
        catalog: RecipeCatalog = .shared
    ) -> String {
        account.title(catalog: catalog)
    }

    private func showPermissionHelpAlert() {
        let alert = NSAlert()
        alert.messageText = "Notifications are off"
        alert.informativeText = """
        J-SOCIAL needs notification permission for banners and sound.

        System Settings → Notifications → J-SOCIAL \
        → allow alerts and sounds.

        Then click the bell again to test.
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "OK")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let accountID = (info[Self.accountIDKey] as? String).flatMap(UUID.init(uuidString:))
        Task { @MainActor in
            self.application.activate(ignoringOtherApps: true)
            if let accountID {
                self.onSelectAccount?(accountID)
            }
        }
        completionHandler()
    }

    /// Foreground presentation: viewing this account → sound only; else banner+sound.
    nonisolated static func foregroundPresentation(
        category: String,
        accountID: UUID?,
        viewingAccountID: UUID?
    ) -> UNNotificationPresentationOptions {
        if category == testCategoryID {
            return [.banner, .sound, .list]
        }
        if let accountID, viewingAccountID == accountID {
            return [.sound]
        }
        return [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // willPresent only runs while the app is in the foreground.
        let info = notification.request.content.userInfo
        let accountID = (info[Self.accountIDKey] as? String).flatMap(UUID.init(uuidString:))
        let viewing = viewingAccountID.withLock { $0 }
        completionHandler(
            Self.foregroundPresentation(
                category: notification.request.content.categoryIdentifier,
                accountID: accountID,
                viewingAccountID: viewing
            )
        )
    }
}
