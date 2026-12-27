import AppKit
import SwiftUI

struct MainWindowView: View {
    @Bindable var session: AppSession
    @State private var isAddingAccount = false
    @State private var editingAccount: Account?
    @State private var accountPendingDeletion: Account?
    @State private var editorDraft = AccountDraft.blank()
    @State private var saveError: String?
    @State private var removeError: String?

    var body: some View {
        VStack(spacing: 0) {
            TitleBarView(
                session: session,
                onAdd: beginAddingAccount,
                onEdit: beginEditing,
                onDelete: { accountPendingDeletion = $0 },
                onBack: session.goBack,
                onReload: session.reloadSelectedPage,
                onReset: session.goToStartPage,
                onToggleMute: {
                    guard let account = session.selectedAccount else { return }
                    session.setMuted(account.id, muted: !account.isMuted)
                }
            )

            ServiceContentView(session: session, onAddAccount: beginAddingAccount)
        }
        .frame(minWidth: 900, minHeight: 640)
        .background(MouseBackButtonMonitor(onBack: session.goBack))
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .ignoresSafeArea(.container, edges: .top)
        .sheet(isPresented: $isAddingAccount) { addAccountSheet }
        .onChange(of: session.isNewAccountRequested, initial: true) {
            guard session.takeNewAccountRequest(), !isAddingAccount, editingAccount == nil else { return }
            beginAddingAccount()
        }
        .sheet(item: $editingAccount) { account in editAccountSheet(account) }
        .confirmationDialog(
            "Remove account?",
            isPresented: deleteDialogPresented,
            presenting: accountPendingDeletion
        ) { account in
            Button("Remove \"\(account.shortLabel)\"", role: .destructive) {
                removeAccount(account)
            }
            Button("Cancel", role: .cancel) {
                accountPendingDeletion = nil
            }
        } message: { account in
            Text("Removes \"\(account.title())\" from J-SOCIAL and deletes its saved login and site data. This cannot be undone.")
        }
        .alert(
            loadIssueTitle,
            isPresented: loadIssuePresented,
            presenting: session.accountsLoadIssue
        ) { issue in
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([issue.backupURL])
                session.acknowledgeAccountsLoadIssue()
            }
            Button("OK", role: .cancel) {
                session.acknowledgeAccountsLoadIssue()
            }
        } message: { issue in
            Text(loadIssueMessage(issue))
        }
        .alert(
            "Could Not Remove Account",
            isPresented: removeErrorPresented,
            presenting: removeError
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    private var addAccountSheet: some View {
        AccountEditorSheet(
            title: "Add Account",
            existingAccountID: nil,
            existingLabels: session.accountStore.accounts.map(\.shortLabel),
            draft: $editorDraft,
            saveError: saveError,
            onCancel: { isAddingAccount = false },
            onSave: saveNewAccount
        )
    }

    private func editAccountSheet(_ account: Account) -> some View {
        AccountEditorSheet(
            title: "Edit Account",
            existingAccountID: account.id,
            draft: $editorDraft,
            saveError: saveError,
            onCancel: { editingAccount = nil },
            onSave: { saveEditedAccount(account.id) },
            onProfileFetch: { triggerProfilePictureFetch(for: account.id) }
        )
        .onAppear {
            editorDraft = AccountDraft.from(account)
            saveError = nil
        }
    }

    private var deleteDialogPresented: Binding<Bool> {
        Binding(
            get: { accountPendingDeletion != nil },
            set: { if !$0 { accountPendingDeletion = nil } }
        )
    }

    private var loadIssuePresented: Binding<Bool> {
        Binding(
            get: { session.accountsLoadIssue != nil },
            set: { if !$0 { session.acknowledgeAccountsLoadIssue() } }
        )
    }

    private var loadIssueTitle: String {
        switch session.accountsLoadIssue?.kind {
        case .accountsLeftOut: "Some accounts could not be loaded"
        case .unreadable, nil: "Your accounts could not be loaded"
        }
    }

    private func loadIssueMessage(_ issue: AccountsLoadIssue) -> String {
        let backupName = issue.backupURL.lastPathComponent
        switch issue.kind {
        case .unreadable:
            return "The accounts file could not be read, so J-SOCIAL started without accounts. The original file was kept as “\(backupName)”."
        case .accountsLeftOut(let count):
            let what = count == 1 ? "1 account could not be read and was left out" : "\(count) accounts could not be read and were left out"
            return "\(what). Your other accounts are fine. A copy of the original file was kept as “\(backupName)”."
        }
    }

    private var removeErrorPresented: Binding<Bool> {
        Binding(
            get: { removeError != nil },
            set: { if !$0 { removeError = nil } }
        )
    }

    private func beginAddingAccount() {
        RecipeCatalog.shared.reload()
        editorDraft = AccountDraft.blank()
        saveError = nil
        isAddingAccount = true
    }

    private func beginEditing(_ account: Account) {
        editorDraft = AccountDraft.from(account)
        saveError = nil
        editingAccount = account
    }

    private func saveNewAccount() {
        saveError = nil
        do {
            _ = try session.addAccount(from: editorDraft)
            isAddingAccount = false
        } catch {
            saveError = AccountSaveErrorText.message(for: error)
        }
    }

    private func saveEditedAccount(_ id: UUID) {
        saveError = nil
        do {
            try session.updateAccount(id: id, from: editorDraft)
            editingAccount = nil
        } catch {
            saveError = AccountSaveErrorText.message(for: error)
        }
    }

    private func removeAccount(_ account: Account) {
        do {
            try session.removeAccount(id: account.id)
            accountPendingDeletion = nil
        } catch {
            removeError = AccountSaveErrorText.message(for: error)
            accountPendingDeletion = nil
        }
    }

    /// Manually fire the JS profile-picture provider on the live web view (if any).
    /// The bytes flow back through the bridge and AppSession applies them.
    private func triggerProfilePictureFetch(for accountID: UUID) {
        Task { @MainActor in
            await session.webManager.evaluateProfilePictureScript(for: accountID)
        }
    }
}
