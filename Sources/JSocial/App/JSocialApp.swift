import SwiftUI

@main
struct JSocialApp: App {
    @NSApplicationDelegateAdaptor(JSocialAppDelegate.self) private var appDelegate
    @ObservedObject private var preferencesStore = PreferencesStore.shared
    @State private var session: AppSession?
    @State private var startupError: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        // Single main window (not WindowGroup): Dock reopen after red-X must
        // recreate one scene, not spawn extras via openWindow(id:).
        Window("J-SOCIAL", id: MainWindowScene.id) {
            Group {
                if let session {
                    MainWindowView(session: session)
                } else if let startupError {
                    StartupErrorView(errorDescription: startupError) {
                        self.startupError = nil
                    }
                } else {
                    ProgressView("Starting J-SOCIAL…")
                        .frame(minWidth: 900, minHeight: 640)
                        .task {
                            do {
                                // Touch shared stores so preferences.json + recipes/ exist for advanced edits.
                                _ = PreferencesStore.shared.current
                                _ = RecipeCatalog.shared.allRecipes
                                let store = try AccountStore()
                                self.session = AppSession(accountStore: store)
                            } catch {
                                startupError = error.localizedDescription
                            }
                        }
                }
            }
            .preferredColorScheme(preferencesStore.current.appearance.preferredColorScheme)
            .background(MainWindowOpenRegistrar(appDelegate: appDelegate))
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    session?.resumeBackgroundWork()
                case .inactive, .background:
                    session?.pauseBackgroundWork()
                @unknown default:
                    break
                }
            }
        }
        .defaultSize(width: 1100, height: 740)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .commands {
            AccountCommands(session: session) {
                appDelegate.presentMainWindow(from: NSApp)
            }
            CommandGroup(after: .sidebar) {
                Toggle(
                    "Show Stats",
                    isOn: Binding(
                        get: { preferencesStore.current.showTitleBarStats },
                        set: { newValue in
                            var prefs = preferencesStore.current
                            prefs.showTitleBarStats = newValue
                            try? PreferencesStore.shared.save(prefs)
                        }
                    )
                )
            }
        }

        Settings {
            TabView {
                SettingsView()
                    .tabItem { Label("General", systemImage: "gearshape") }

                DiagnosticsView(session: session)
                    .tabItem { Label("Diagnostics", systemImage: "stethoscope") }
            }
            .preferredColorScheme(preferencesStore.current.appearance.preferredColorScheme)
            .frame(width: 440, height: 620)
        }
    }
}

/// File → New Account, the Account menu, and ⌘1 … ⌘9. Everything goes through `AppSession`.
/// The menu items are views so their reads of the session are observed and the menus stay current.
private struct AccountCommands: Commands {
    let session: AppSession?
    let showMainWindow: () -> Void

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Account…") {
                showMainWindow()
                session?.requestNewAccount()
            }
            .keyboardShortcut("n")
            .disabled(session == nil)
        }

        CommandMenu("Account") {
            AccountMenuItems(session: session)
        }
    }
}

private struct AccountMenuItems: View {
    let session: AppSession?

    var body: some View {
        let availability = session?.commandAvailability
            ?? AppCommandAvailability(hasSelection: false, pageCanGoBack: false)

        Button("Reload Page") { session?.reloadSelectedPage() }
            .keyboardShortcut("r")
            .disabled(!availability.canReload)
        Button("Back") { session?.goBack() }
            .keyboardShortcut("[")
            .disabled(!availability.canGoBack)
        Button("Go to Start Page") { session?.goToStartPage() }
            .keyboardShortcut("h", modifiers: [.command, .shift])
            .disabled(!availability.canGoToStartPage)

        if let session {
            let numbered = AppCommandPolicy.numbered(session.accountStore.orderedAccounts())
            if !numbered.isEmpty {
                Divider()
            }
            ForEach(numbered, id: \.item.id) { entry in
                Button(entry.item.title()) { session.selectAccount(number: entry.number) }
                    .keyboardShortcut(KeyEquivalent(Character(String(entry.number))))
            }
        }
    }
}

/// Captures SwiftUI `openWindow` for Dock reopen after red-X close.
/// The action is scene-scoped and remains valid after the window is destroyed.
private struct MainWindowOpenRegistrar: View {
    @Environment(\.openWindow) private var openWindow
    let appDelegate: JSocialAppDelegate

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onAppear {
                appDelegate.setMainWindowOpener {
                    openWindow(id: MainWindowScene.id)
                }
            }
    }
}
