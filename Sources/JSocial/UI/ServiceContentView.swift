import SwiftUI

struct ServiceContentView: View {
    @Bindable var session: AppSession
    let onAddAccount: () -> Void
    @State private var isConfirmingClosePage = false

    private var isRevealReady: Bool {
        session.webManager.isContentRevealReady
    }

    var body: some View {
        ZStack {
            if let webView = session.webManager.webView {
                WebViewHost(
                    webView: webView,
                    onContentSizeChange: { size in
                        session.webManager.reportContentSize(size)
                    }
                )
                    // Generation only — host swaps WKWebView on warm account switch without remount.
                    // Bumps when the *active* instance is replaced (Home / dead recover).
                    .id(session.webManager.webViewGeneration)
                    .opacity(isRevealReady ? 1 : 0)
                    .allowsHitTesting(isRevealReady)

                if let account = session.selectedAccount {
                    switch session.webManager.loadState {
                    case .failed(let message):
                        failedOverlay(account: account, message: message)
                    case .loading, .unloaded, .loaded:
                        if !isRevealReady {
                            LoadingServiceView(account: account)
                                .transition(.opacity)
                        }
                    }
                }
            } else if let account = session.selectedAccount {
                switch session.webManager.loadState {
                case .failed(let message):
                    failedOverlay(account: account, message: message)
                case .unloaded:
                    EmptyServiceView(account: account)
                case .loading:
                    LoadingServiceView(account: account)
                case .loaded:
                    EmptyServiceView(account: account)
                }
            } else {
                ContentUnavailableView {
                    Label("No accounts yet", systemImage: "person.crop.circle.badge.plus")
                } description: {
                    Text("J-SOCIAL keeps your web accounts, like Gmail, Instagram and WhatsApp, signed in side by side in one window.")
                } actions: {
                    Button("Add your first account", action: onAddAccount)
                        .buttonStyle(.borderedProminent)
                        .tint(BrandColor.pink)
                        .controlSize(.large)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isRevealReady)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu {
            Button("Go to Start Page", action: session.goToStartPage)
            Button("Reload Page", action: session.reloadSelectedPage)
            Button("Close Page…") { isConfirmingClosePage = true }
                .disabled(session.selectedAccount == nil)
        }
        .confirmationDialog("Close this page?", isPresented: $isConfirmingClosePage) {
            Button("Close Page", action: session.closeCurrentPage)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Frees memory. Anything typed but not sent is lost, and alerts may stop until you click the account again.")
        }
    }

    @ViewBuilder
    private func failedOverlay(account: Account, message: String) -> some View {
        VStack(spacing: 12) {
            Text("Couldn’t load \(account.title())")
                .font(.headline)
            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry", action: session.reloadSelectedPage)
                .help("Same as Account → Reload Page (⌘R)")
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
