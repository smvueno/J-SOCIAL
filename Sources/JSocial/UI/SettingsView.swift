import SwiftUI

/// Native Settings window (⌘,).
struct SettingsView: View {
    @ObservedObject private var store = PreferencesStore.shared
    @State private var preferences = PreferencesStore.shared.current
    @State private var saveError: String?

    var body: some View {
        Form {
            Section {
                Stepper(value: $preferences.maxWarmWebViews, in: 1...12) {
                    Text("Accounts kept loaded: \(preferences.maxWarmWebViews)")
                }
                Text("More means faster switching and instant alerts for more accounts, but uses more memory. Always warm accounts do not count.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Speed and memory")
            }

            Section {
                KeepAliveModeCards(policy: $preferences.defaultKeepAlivePolicy)
                Text("Each service already picks how it stays ready when you add it. This choice is used for services that do not, and when you stop keeping an account always warm.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("New accounts")
            }

            Section {
                Toggle("Load accounts when J-SOCIAL opens", isOn: $preferences.startupWarmEnabled)
                Text("Opens each account briefly to keep you logged in and update unread counts. Uses more memory while starting.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("When J-SOCIAL opens")
            }

            Section {
                Picker("Appearance", selection: $preferences.appearance) {
                    ForEach(AppearancePreference.allCases, id: \.self) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                Text("Automatic follows macOS light or dark. Light and Dark stay fixed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Appearance")
            }

            Section {
                Toggle("Show names under account icons", isOn: $preferences.showDockTitles)
                Text("When off, the top bar shows icons only and gets thinner. Memory and CPU use can be shown with View → Show Stats.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Top bar")
            }
        }
        .formStyle(.grouped)
        .padding(8)
        .frame(width: 420)
        .onChange(of: preferences) { _, newValue in
            persist(newValue)
        }
        .onChange(of: store.current) { _, newValue in
            if newValue != preferences { preferences = newValue }
        }
        .alert("Could Not Save Settings", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    private func persist(_ value: AppPreferences) {
        do {
            try PreferencesStore.shared.save(value)
        } catch {
            saveError = "Check disk permissions for Application Support/J-SOCIAL."
        }
    }
}
