import SwiftUI

@main
struct JSocialApp: App {
    @NSApplicationDelegateAdaptor(JSocialAppDelegate.self) private var appDelegate
    @ObservedObject private var preferencesStore = PreferencesStore.shared
    @State private var session: AppSession?
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        // Single main window (not WindowGroup): Dock reopen after red-X must
        // recreate one scene, not spawn extras via openWindow(id:).
        Window("J-SOCIAL", id: MainWindowScene.id) {
            Group {
                if let session {
                    MainWindowView(session: session)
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
                                // Keep UI alive; store failures surface via empty state.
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
                SettingsView(
                    pinCount: { session?.pinnedAccountCount ?? 0 }
                )
                .tabItem { Label("General", systemImage: "gearshape") }

                DiagnosticsView(session: session)
                    .tabItem { Label("Diagnostics", systemImage: "stethoscope") }
            }
            .preferredColorScheme(preferencesStore.current.appearance.preferredColorScheme)
            .frame(width: 440, height: 620)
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
