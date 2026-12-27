import AppKit
import SwiftUI

/// Accent colours from j-social-color-design-rules.md. Light mode uses the deeper versions.
enum BrandColor {
    /// The main action on a screen.
    static let pink = Color(nsColor: adaptive(light: 0xDE218F, dark: 0xF735B2))
    /// A selected choice.
    static let coral = Color(nsColor: adaptive(light: 0xEA4D3C, dark: 0xFF6551))
    /// Small notification accents.
    static let orange = Color(nsColor: adaptive(light: 0xE98513, dark: 0xFF9E24))
    /// Loaded and ready.
    static let lime = Color(nsColor: adaptive(light: 0x5DAA28, dark: 0x87E734))

    static func adaptive(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return rgb(isDark ? dark : light)
        }
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
