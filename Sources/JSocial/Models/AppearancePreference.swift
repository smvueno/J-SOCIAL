import AppKit
import Foundation
import SwiftUI

/// App-wide light/dark choice. Automatic follows macOS.
enum AppearancePreference: String, Codable, CaseIterable, Sendable, Hashable {
    case automatic
    case light
    case dark

    var displayName: String {
        switch self {
        case .automatic: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// `nil` follows the system appearance.
    var preferredColorScheme: ColorScheme? {
        switch self {
        case .automatic: nil
        case .light: .light
        case .dark: .dark
        }
    }

    @MainActor
    func applyToApplication() {
        // Unit tests construct PreferencesStore without a running NSApplication.
        guard let app = NSApp else { return }
        switch self {
        case .automatic:
            app.appearance = nil
        case .light:
            app.appearance = NSAppearance(named: .aqua)
        case .dark:
            app.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
