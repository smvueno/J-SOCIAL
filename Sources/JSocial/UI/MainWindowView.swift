import SwiftUI

struct MainWindowView: View {
    @Bindable var session: AppSession
    @State private var isAddingAccount = false
    @State private var editingAccount: Account?
    @State private var accountPendingDeletion: Account?
    @State private var editorDraft = AccountDraft.new()
    @State private var editorError: String?

    var body: some View {
        VStack(spacing: 0) {
            TitleBarView(
                session: session,
                onAdd: beginAddingAccount,
                onEdit: beginEditing,
                onDelete: { accountPendingDeletion = $0 },
                onBack: { session.webManager.goBack() },
                onReload: { session.webManager.reload() },
                onReset: {
                    guard let id = session.selectedAccountID else { return }
                    session.resetToStartPage(id)
                },
                onToggleMute: {
                    guard let account = session.selectedAccount else { return }
                    session.setMuted(account.id, muted: !account.isMuted)
                }
            )

            ServiceContentView(session: session)
        }
        .frame(minWidth: 900, minHeight: 640)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .ignoresSafeArea(.container, edges: .top)
        .sheet(isPresented: $isAddingAccount) { addAccountSheet }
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
            Text("Removes \"\(account.title())\" from J-SOCIAL. Web login data for this account stays in its WebKit profile until cleared separately.")
        }
        .alert("Could Not Save Account", isPresented: editorErrorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(editorError ?? "")
        }
    }

    private var addAccountSheet: some View {
        AccountEditorSheet(
            title: "Add Account",
            showsServicePicker: true,
            existingAccountID: nil,
            draft: $editorDraft,
            onCancel: { isAddingAccount = false },
            onSave: saveNewAccount
        )
    }

    private func editAccountSheet(_ account: Account) -> some View {
        AccountEditorSheet(
            title: "Edit Account",
            showsServicePicker: false,
            existingAccountID: account.id,
            draft: $editorDraft,
            onCancel: { editingAccount = nil },
            onSave: { saveEditedAccount(account.id) },
            onProfileFetch: { triggerProfilePictureFetch(for: account.id) }
        )
        .onAppear {
            editorDraft = AccountDraft.from(account)
            editorError = nil
        }
    }

    private var deleteDialogPresented: Binding<Bool> {
        Binding(
            get: { accountPendingDeletion != nil },
            set: { if !$0 { accountPendingDeletion = nil } }
        )
    }

    private var editorErrorPresented: Binding<Bool> {
        Binding(
            get: { editorError != nil },
            set: { if !$0 { editorError = nil } }
        )
    }

    private func beginAddingAccount() {
        RecipeCatalog.shared.reload()
        editorDraft = AccountDraft.new()
        editorError = nil
        isAddingAccount = true
    }

    private func beginEditing(_ account: Account) {
        editorDraft = AccountDraft.from(account)
        editorError = nil
        editingAccount = account
    }

    private func saveNewAccount() {
        do {
            _ = try session.addAccount(from: editorDraft)
            isAddingAccount = false
        } catch {
            editorError = "Check the display name, short label, and a valid http(s) URL."
        }
    }

    private func saveEditedAccount(_ id: UUID) {
        do {
            try session.updateAccount(id: id, from: editorDraft)
            editingAccount = nil
        } catch {
            editorError = "Check the display name, short label, and a valid http(s) URL."
        }
    }

    private func removeAccount(_ account: Account) {
        do {
            try session.removeAccount(id: account.id)
            accountPendingDeletion = nil
        } catch {
            editorError = "Could not remove the account."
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
