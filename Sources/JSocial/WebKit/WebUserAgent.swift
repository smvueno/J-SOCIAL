import Foundation

enum WebUserAgent {
    /// Instagram and other WebKit-first sites that reject non-Safari UAs.
    static func safariCompatible() -> String {
        let version = installedSafariVersion() ?? "18.6"
        return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(version) Safari/605.1.15"
    }

    static func chromeCompatible(chromeVersion: String = PreferencesStore.shared.current.chromeVersion) -> String {
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/\(chromeVersion) Safari/537.36"
    }

    static func forRecipe(
        _ recipe: Recipe,
        preferences: AppPreferences = PreferencesStore.shared.current
    ) -> String {
        switch recipe.userAgent {
        case .safari:
            safariCompatible()
        case .chrome:
            chromeCompatible(chromeVersion: preferences.chromeVersion)
        case .custom:
            if let custom = recipe.customUserAgent, !custom.isEmpty {
                custom
            } else {
                chromeCompatible(chromeVersion: preferences.chromeVersion)
            }
        }
    }

    static func installedSafariVersion() -> String? {
        let url = URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist")
        guard FileManager.default.fileExists(atPath: url.path),
              let dict = NSDictionary(contentsOf: url),
              let version = dict["CFBundleShortVersionString"] as? String,
              !version.isEmpty
        else {
            return nil
        }
        return version
    }
}
