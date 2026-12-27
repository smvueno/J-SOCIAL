import AppKit
import SwiftUI

/// Debug helpers: warm slots, always-warm count, open log / recipes folder.
struct DiagnosticsView: View {
    var session: AppSession?

    var body: some View {
        Form {
            Section {
                if let session {
                    LabeledContent("Warm slots") {
                        Text("\(session.webManager.warmSlotCount) / \(session.maxWarmSlots)")
                            .monospacedDigit()
                    }
                    LabeledContent(KeepAliveWording.name(.alwaysWarm)) {
                        Text("\(session.pinnedAccountCount)")
                            .monospacedDigit()
                    }
                    LabeledContent("Accounts") {
                        Text("\(session.accountStore.accounts.count)")
                            .monospacedDigit()
                    }

                    ForEach(session.accountStore.orderedAccounts()) { account in
                        LabeledContent(account.shortLabel) {
                            Text(diagnosticsLine(for: account, session: session))
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                } else {
                    Text("App is still starting…")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Runtime")
            }

            Section {
                Button("Send test notification") {
                    session?.sendTestNotification()
                }
                .disabled(session?.selectedAccount == nil)
                Text("Uses the selected account. Grants permission if needed; still fires while the app is frontmost.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Notifications")
            }

            Section {
                Button("Reveal recipes folder") {
                    revealRecipesFolder()
                }
                Button("Open unread-debug.log") {
                    openUnreadDebugLog()
                }
                Button("Re-fetch profile pictures") {
                    Task { await session?.refetchAllProfilePictures() }
                }
                Text("The log holds unread counts, notification decisions, web page events and profile picture fetches, by account name. It never holds senders or message text. If a site redesign breaks counts, the recipe’s `unread.js` needs an update.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Files")
            }

            Section {
                let issues = RecipeCatalog.shared.loadIssues
                if issues.isEmpty {
                    Text("No recipe pack problems.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(issues) { issue in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(issue.folder)
                                .font(.body.weight(.medium))
                            Text(issue.reason)
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } header: {
                Text("Recipe packs")
            }
        }
        .formStyle(.grouped)
        .padding(8)
        .onAppear {
            RecipeCatalog.shared.reload()
        }
    }

    private func diagnosticsLine(for account: Account, session: AppSession) -> String {
        let life = session.webManager.lifecycleState(for: account.id)
        let lifeLabel: String
        switch life {
        case .active: lifeLabel = "active"
        case .warm: lifeLabel = "warm"
        case .cold: lifeLabel = "cold"
        }
        var parts = [lifeLabel, KeepAliveWording.name(account.keepAlivePolicy)]
        if account.isMuted { parts.append("muted") }
        let unread = session.unread.count(for: account.id)
        if unread > 0 { parts.append("unread=\(unread)") }
        return parts.joined(separator: " · ")
    }

    private func revealRecipesFolder() {
        guard let url = try? AppPaths.recipesDirectoryURL() else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func openUnreadDebugLog() {
        guard let dir = try? AppPaths.applicationSupportDirectory() else { return }
        let url = dir.appendingPathComponent("unread-debug.log", isDirectory: false)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: Data())
        }
        NSWorkspace.shared.open(url)
    }
}
