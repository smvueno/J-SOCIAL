import SwiftUI

struct ServiceContentView: View {
    @Bindable var session: AppSession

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
                ContentUnavailableView(
                    "No Account",
                    systemImage: "person.crop.circle.badge.questionmark",
                    description: Text("Seeded accounts appear after first launch.")
                )
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isRevealReady)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu {
            Button("Reset to start page") {
                guard let id = session.selectedAccountID else { return }
                session.resetToStartPage(id)
            }
            Button("Reload service") {
                session.webManager.reload()
            }
            Button("Clear current service view") {
                session.webManager.clearCurrentView()
            }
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
            Button("Retry") {
                session.webManager.retry()
            }
            .keyboardShortcut("r", modifiers: [.command])
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
