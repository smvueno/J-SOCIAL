import Foundation

struct AppPreferences: Codable, Equatable, Sendable {
    var schemaVersion: Int
    var maxWarmWebViews: Int
    var chromeVersion: String
    var systemURLSchemes: [String]
    /// On launch, briefly load accounts (2 at a time by default) to refresh sessions / unread.
    var startupWarmEnabled: Bool
    var startupWarmConcurrency: Int
    /// Keep-alive applied to new accounts when the recipe omits `defaults.keepAlive`.
    var defaultKeepAlivePolicy: AccountKeepAlivePolicy
    /// Default check interval when the recipe omits `defaults.checkIntervalSeconds`.
    var defaultCheckIntervalSeconds: Int
    /// Default Keep loaded for when the recipe omits `defaults.idleCoolSeconds`.
    var defaultIdleCoolSeconds: Int
    /// Light / Dark / Automatic (follow macOS). Default Automatic for new installs and legacy prefs.
    var appearance: AppearancePreference
    /// When false, dock shows icons only (no short-label text); title bar shrinks.
    var showDockTitles: Bool
    /// When false, hide title-bar pool/CPU/RAM stats and stop sampling.
    var showTitleBarStats: Bool

    static let `default` = AppPreferences(
        schemaVersion: 1,
        maxWarmWebViews: 4,
        chromeVersion: "136.0.0.0",
        systemURLSchemes: ["mailto", "tel", "sms", "facetime", "facetime-audio"],
        startupWarmEnabled: true,
        startupWarmConcurrency: 2,
        defaultKeepAlivePolicy: .smartWarm,
        defaultCheckIntervalSeconds: AccountKeepAliveLimits.defaultIntervalSeconds,
        defaultIdleCoolSeconds: AccountKeepAliveLimits.defaultIdleCoolSeconds,
        appearance: .automatic,
        showDockTitles: true,
        showTitleBarStats: true
    )

    init(
        schemaVersion: Int = 1,
        maxWarmWebViews: Int = 4,
        chromeVersion: String = "136.0.0.0",
        systemURLSchemes: [String] = AppPreferences.default.systemURLSchemes,
        startupWarmEnabled: Bool = true,
        startupWarmConcurrency: Int = 2,
        defaultKeepAlivePolicy: AccountKeepAlivePolicy = .smartWarm,
        defaultCheckIntervalSeconds: Int = AccountKeepAliveLimits.defaultIntervalSeconds,
        defaultIdleCoolSeconds: Int = AccountKeepAliveLimits.defaultIdleCoolSeconds,
        appearance: AppearancePreference = .automatic,
        showDockTitles: Bool = true,
        showTitleBarStats: Bool = true
    ) {
        self.schemaVersion = schemaVersion
        self.maxWarmWebViews = Swift.max(1, maxWarmWebViews)
        self.chromeVersion = chromeVersion
        self.systemURLSchemes = systemURLSchemes
        self.startupWarmEnabled = startupWarmEnabled
        self.startupWarmConcurrency = Swift.max(1, startupWarmConcurrency)
        self.defaultKeepAlivePolicy = defaultKeepAlivePolicy
        self.defaultCheckIntervalSeconds = AccountKeepAliveLimits.clampInterval(defaultCheckIntervalSeconds)
        self.defaultIdleCoolSeconds = AccountKeepAliveLimits.clampIdleCool(defaultIdleCoolSeconds)
        self.appearance = appearance
        self.showDockTitles = showDockTitles
        self.showTitleBarStats = showTitleBarStats
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        let maxSlots = try c.decodeIfPresent(Int.self, forKey: .maxWarmWebViews) ?? Self.default.maxWarmWebViews
        maxWarmWebViews = Swift.max(1, maxSlots)
        chromeVersion = try c.decodeIfPresent(String.self, forKey: .chromeVersion) ?? Self.default.chromeVersion
        systemURLSchemes = try c.decodeIfPresent([String].self, forKey: .systemURLSchemes)
            ?? Self.default.systemURLSchemes
        startupWarmEnabled = try c.decodeIfPresent(Bool.self, forKey: .startupWarmEnabled) ?? true
        let concurrency = try c.decodeIfPresent(Int.self, forKey: .startupWarmConcurrency)
            ?? Self.default.startupWarmConcurrency
        startupWarmConcurrency = Swift.max(1, concurrency)
        defaultKeepAlivePolicy = try c.decodeIfPresent(
            AccountKeepAlivePolicy.self,
            forKey: .defaultKeepAlivePolicy
        ) ?? .smartWarm
        let interval = try c.decodeIfPresent(Int.self, forKey: .defaultCheckIntervalSeconds)
            ?? AccountKeepAliveLimits.defaultIntervalSeconds
        defaultCheckIntervalSeconds = AccountKeepAliveLimits.clampInterval(interval)
        let cool = try c.decodeIfPresent(Int.self, forKey: .defaultIdleCoolSeconds)
            ?? AccountKeepAliveLimits.defaultIdleCoolSeconds
        defaultIdleCoolSeconds = AccountKeepAliveLimits.clampIdleCool(cool)
        appearance = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearance) ?? .automatic
        showDockTitles = try c.decodeIfPresent(Bool.self, forKey: .showDockTitles) ?? true
        showTitleBarStats = try c.decodeIfPresent(Bool.self, forKey: .showTitleBarStats) ?? true
    }
}
