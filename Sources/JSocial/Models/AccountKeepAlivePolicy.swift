import Foundation

enum AccountKeepAlivePolicy: String, CaseIterable, Sendable, Hashable {
    case alwaysWarm
    case smartWarm
    case scheduledCheck

    /// Among non-pin candidates, prefer evicting smart/scheduled before always-warm.
    /// Pins are excluded from capacity eviction entirely (`WebViewWarmPool.evictionOrder`).
    var evictionPriority: Int {
        switch self {
        case .smartWarm, .scheduledCheck: 0
        case .alwaysWarm: 1
        }
    }

    /// Whether a background check of a sleeping account leaves it loaded afterwards.
    /// Smart warm stays loaded after startup warm, but a scheduled wake only loads, probes and
    /// unloads (as Scheduled does), so a cooled tab never re-warms into another idle cool.
    func staysWarmAfterBackgroundCheck(_ purpose: BackgroundCheckPurpose) -> Bool {
        switch (self, purpose) {
        case (.alwaysWarm, _), (.smartWarm, .startupWarm): true
        case (.smartWarm, .scheduledWake), (.scheduledCheck, _): false
        }
    }
}

/// Why `AccountWebViewManager.performBackgroundCheck` is running.
enum BackgroundCheckPurpose: Sendable {
    /// Launch: load accounts and refresh unread (`StartupWarmCoordinator`).
    case startupWarm
    /// A sleeping account's check interval came due (`ScheduledCheckCoordinator`).
    case scheduledWake
}

extension AccountKeepAlivePolicy: Codable {
    /// Legacy `"coldOnLeave"` loads as Scheduled (same runtime leave/check behavior).
    private static let legacyColdOnLeaveRawValue = "coldOnLeave"

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if raw == Self.legacyColdOnLeaveRawValue {
            self = .scheduledCheck
            return
        }
        guard let value = AccountKeepAlivePolicy(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown keep-alive policy \(raw)"
            )
        }
        self = value
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum AccountKeepAliveLimits {
    /// Default 5 minutes — wake sleeping accounts; raise per account when stable.
    static let defaultIntervalSeconds = 300
    static let minIntervalSeconds = 300
    static let maxIntervalSeconds = 86_400
    /// Frequent · Normal · Quiet ladder through 1 day (floor 5 minutes).
    static let intervalPresetsSeconds = [
        300, 900, 1_800, 3_600, 10_800, 21_600, 43_200, 86_400,
    ]

    /// Hidden backup when Always warm is somehow cold (not user-editable).
    static let alwaysWarmForcedSleepIntervalSeconds = 300

    /// Default 10 minutes unused before smartWarm may leave the warm pool.
    static let defaultIdleCoolSeconds = 600
    static let minIdleCoolSeconds = 300
    static let maxIdleCoolSeconds = 1_800
    /// Keep loaded for ladder: 5m · 10m · 15m · 30m.
    static let idleCoolPresetsSeconds = [300, 600, 900, 1_800]

    static func clampInterval(_ seconds: Int) -> Int {
        min(max(seconds, minIntervalSeconds), maxIntervalSeconds)
    }

    static func clampIdleCool(_ seconds: Int) -> Int {
        min(max(seconds, minIdleCoolSeconds), maxIdleCoolSeconds)
    }

    static func presetLabel(for seconds: Int) -> String {
        switch seconds {
        case 300: "5 minutes"
        case 900: "15 minutes"
        case 1_800: "30 minutes"
        case 3_600: "1 hour"
        case 10_800: "3 hours"
        case 21_600: "6 hours"
        case 43_200: "12 hours"
        case 86_400: "1 day"
        default: "\(seconds)s"
        }
    }

    static func idleCoolLabel(for seconds: Int) -> String {
        switch seconds {
        case 300: "5 minutes"
        case 600: "10 minutes"
        case 900: "15 minutes"
        case 1_800: "30 minutes"
        default: "\(seconds)s"
        }
    }
}
