import SwiftUI

/// Native Settings window (⌘,) for global RAM / keep-alive defaults.
struct SettingsView: View {
    @ObservedObject private var store = PreferencesStore.shared
    @State private var preferences = PreferencesStore.shared.current
    @State private var saveError: String?
    var pinCount: () -> Int = { 0 }

    var body: some View {
        Form {
            Section {
                Stepper(value: $preferences.maxWarmWebViews, in: 1...12) {
                    Text("Max warm WebViews (non-pins): \(preferences.maxWarmWebViews)")
                }
                Text("Caps how many Smart/Scheduled tabs stay loaded. Pins always stay loaded and do not count against this limit. Higher max uses more RAM — keep low on MacBook Air.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                LabeledContent("Pins") {
                    Text("\(pinCount())")
                        .monospacedDigit()
                }
            } header: {
                Text("Memory & instant alerts")
            }

            Section {
                KeepAliveModeCards(
                    policy: $preferences.defaultKeepAlivePolicy,
                    checkIntervalSeconds: $preferences.defaultCheckIntervalSeconds,
                    idleCoolSeconds: $preferences.defaultIdleCoolSeconds
                )
                Text("Applied when adding an account if the recipe omits keep-alive defaults. Recipe defaults still win when a service sets its own. Right-click Pin on the dock for always-warm.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Default keep-alive for new accounts")
            }

            Section {
                Toggle("Warm accounts on launch", isOn: $preferences.startupWarmEnabled)
                Stepper(value: $preferences.startupWarmConcurrency, in: 1...4) {
                    Text("Startup concurrency: \(preferences.startupWarmConcurrency)")
                }
                .disabled(!preferences.startupWarmEnabled)
                Text("Briefly loads accounts at launch to refresh sessions and unread. Uses more RAM at startup.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Startup")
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
                Toggle("Show titles under dock icons", isOn: $preferences.showDockTitles)
                Text("When off, the dock shows icons only and the top bar gets thinner.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Show stats", isOn: $preferences.showTitleBarStats)
                Text("Pool, CPU, and memory centered in the top bar. Also under View → Show Stats.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Dock & title bar")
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
