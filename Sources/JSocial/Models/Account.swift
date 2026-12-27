import Foundation

struct Account: Identifiable, Equatable, Sendable, Hashable {
    let id: UUID
    /// Matches a recipe folder id (`instagram`, `whatsApp`, community ids, …).
    var recipeID: String
    var shortLabel: String
    var groupID: String
    let profileID: UUID
    var defaultURL: URL
    var lastURL: URL?
    var unreadCount: Int
    /// Last count already acknowledged for banners (survives restart).
    var notifiedUnreadCount: Int
    /// Last activity map already acknowledged for banners (survives restart).
    var notifiedActivityKey: String?
    /// Unread count a count-only banner announced that no activity map has matched yet.
    var countOnlyNotified: Int?
    /// `RecentActivityMemory.stored`: hashes of recently acknowledged activity lines.
    var recentActivityKey: String?
    var isMuted: Bool
    var sortOrder: Int
    var iconKind: AccountIconKind
    var iconValue: String?
    /// Preferred source for the dock icon. Defaults to `.serviceIcon`; legacy
    /// accounts.json (pre-iconSource) are mapped to `.serviceIcon` on first decode.
    var iconSource: AccountIconSource = .serviceIcon
    /// Simple Icons slug captured from the recipe at add time; nil for custom services
    /// or recipes that opt out. The Service Icon fetcher uses this to re-download.
    var iconSlug: String?
    var keepAlivePolicy: AccountKeepAlivePolicy
    var checkIntervalSeconds: Int
    /// Unused time before `smartWarm` may leave the warm pool.
    var idleCoolSeconds: Int
    /// Last time the user selected this account (usage priority).
    var lastSelectedAt: Date?
    /// When true, external / new-window off-site links open in the system browser.
    var openExternalLinks: Bool
    /// Extra host suffixes kept in-app (e.g. `facebook.com` for Meta login). Derived start-URL root is always included.
    var allowedHostSuffixes: [String]
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        recipeID: String,
        shortLabel: String,
        groupID: String? = nil,
        profileID: UUID = UUID(),
        defaultURL: URL,
        lastURL: URL? = nil,
        unreadCount: Int = 0,
        notifiedUnreadCount: Int? = nil,
        notifiedActivityKey: String? = nil,
        isMuted: Bool = false,
        sortOrder: Int = 0,
        iconKind: AccountIconKind = .monogram,
        iconValue: String? = nil,
        iconSource: AccountIconSource = .serviceIcon,
        iconSlug: String? = nil,
        keepAlivePolicy: AccountKeepAlivePolicy = .smartWarm,
        checkIntervalSeconds: Int = AccountKeepAliveLimits.defaultIntervalSeconds,
        idleCoolSeconds: Int = AccountKeepAliveLimits.defaultIdleCoolSeconds,
        lastSelectedAt: Date? = nil,
        openExternalLinks: Bool = true,
        allowedHostSuffixes: [String] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        catalog: RecipeCatalog = .shared
    ) {
        self.id = id
        self.recipeID = recipeID
        self.shortLabel = shortLabel
        self.groupID = groupID ?? catalog.recipe(id: recipeID).groupId
        self.profileID = profileID
        self.defaultURL = defaultURL
        self.lastURL = lastURL
        self.unreadCount = max(0, unreadCount)
        self.notifiedUnreadCount = max(0, notifiedUnreadCount ?? self.unreadCount)
        self.notifiedActivityKey = notifiedActivityKey
        self.isMuted = isMuted
        self.sortOrder = sortOrder
        self.iconKind = iconKind
        self.iconValue = iconValue
        self.iconSource = iconSource
        self.iconSlug = iconSlug
        self.keepAlivePolicy = keepAlivePolicy
        self.checkIntervalSeconds = AccountKeepAliveLimits.clampInterval(checkIntervalSeconds)
        self.idleCoolSeconds = AccountKeepAliveLimits.clampIdleCool(idleCoolSeconds)
        self.lastSelectedAt = lastSelectedAt
        self.openExternalLinks = openExternalLinks
        self.allowedHostSuffixes = allowedHostSuffixes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var effectiveURL: URL {
        lastURL ?? defaultURL
    }

    /// e.g. "WhatsApp — Bookings"
    func title(catalog: RecipeCatalog = .shared) -> String {
        "\(catalog.recipe(id: recipeID).displayName) — \(shortLabel)"
    }
}

extension Account: Codable {
    enum CodingKeys: String, CodingKey {
        case id, recipeID, serviceKind, shortLabel, groupID, profileID
        case defaultURL, lastURL, unreadCount, notifiedUnreadCount, notifiedActivityKey
        case countOnlyNotified, recentActivityKey
        case isMuted, sortOrder
        case iconKind, iconValue, iconSource, iconSlug
        case keepAlivePolicy, checkIntervalSeconds
        case idleCoolSeconds, lastSelectedAt
        case openExternalLinks, allowedHostSuffixes
        case createdAt, updatedAt
        /// Legacy — ignored on decode, never encoded.
        case displayName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        if let id = try container.decodeIfPresent(String.self, forKey: .recipeID) {
            recipeID = id
        } else if let legacy = try container.decodeIfPresent(String.self, forKey: .serviceKind) {
            recipeID = legacy
        } else {
            recipeID = RecipeID.custom
        }
        shortLabel = try container.decode(String.self, forKey: .shortLabel)
        groupID = try container.decodeIfPresent(String.self, forKey: .groupID)
            ?? RecipeCatalog.shared.recipe(id: recipeID).groupId
        // A missing profile cannot be recovered: the account keeps its place but needs a new sign-in.
        profileID = try container.decodeIfPresent(UUID.self, forKey: .profileID) ?? UUID()
        defaultURL = try container.decode(URL.self, forKey: .defaultURL)
        lastURL = try container.decodeIfPresent(URL.self, forKey: .lastURL)
        unreadCount = try container.decodeIfPresent(Int.self, forKey: .unreadCount) ?? 0
        // Missing key → treat current badge as already notified (no restart spam).
        notifiedUnreadCount = try container.decodeIfPresent(Int.self, forKey: .notifiedUnreadCount)
            ?? unreadCount
        notifiedActivityKey = try container.decodeIfPresent(String.self, forKey: .notifiedActivityKey)
        countOnlyNotified = try container.decodeIfPresent(Int.self, forKey: .countOnlyNotified)
        recentActivityKey = try container.decodeIfPresent(String.self, forKey: .recentActivityKey)
        isMuted = try container.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        sortOrder = try container.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        iconKind = try container.decodeIfPresent(AccountIconKind.self, forKey: .iconKind) ?? .monogram
        iconValue = try container.decodeIfPresent(String.self, forKey: .iconValue)
        iconSlug = try container.decodeIfPresent(String.self, forKey: .iconSlug)
        let storedSource = try container.decodeIfPresent(AccountIconSource.self, forKey: .iconSource)
        iconSource = Account.migrateIconSource(
            stored: storedSource,
            iconKind: iconKind,
            iconValue: iconValue
        )
        keepAlivePolicy = try container.decodeIfPresent(AccountKeepAlivePolicy.self, forKey: .keepAlivePolicy) ?? .smartWarm
        let interval = try container.decodeIfPresent(Int.self, forKey: .checkIntervalSeconds)
            ?? AccountKeepAliveLimits.defaultIntervalSeconds
        checkIntervalSeconds = AccountKeepAliveLimits.clampInterval(interval)
        let cool = try container.decodeIfPresent(Int.self, forKey: .idleCoolSeconds)
            ?? AccountKeepAliveLimits.defaultIdleCoolSeconds
        idleCoolSeconds = AccountKeepAliveLimits.clampIdleCool(cool)
        lastSelectedAt = try container.decodeIfPresent(Date.self, forKey: .lastSelectedAt)
        openExternalLinks = try container.decodeIfPresent(Bool.self, forKey: .openExternalLinks) ?? true
        allowedHostSuffixes = try container.decodeIfPresent([String].self, forKey: .allowedHostSuffixes) ?? []
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        _ = try container.decodeIfPresent(String.self, forKey: .displayName)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(recipeID, forKey: .recipeID)
        try container.encode(shortLabel, forKey: .shortLabel)
        try container.encode(groupID, forKey: .groupID)
        try container.encode(profileID, forKey: .profileID)
        try container.encode(defaultURL, forKey: .defaultURL)
        try container.encodeIfPresent(lastURL, forKey: .lastURL)
        try container.encode(unreadCount, forKey: .unreadCount)
        try container.encode(notifiedUnreadCount, forKey: .notifiedUnreadCount)
        try container.encodeIfPresent(notifiedActivityKey, forKey: .notifiedActivityKey)
        try container.encodeIfPresent(countOnlyNotified, forKey: .countOnlyNotified)
        try container.encodeIfPresent(recentActivityKey, forKey: .recentActivityKey)
        try container.encode(isMuted, forKey: .isMuted)
        try container.encode(sortOrder, forKey: .sortOrder)
        try container.encode(iconKind, forKey: .iconKind)
        try container.encodeIfPresent(iconValue, forKey: .iconValue)
        try container.encode(iconSource, forKey: .iconSource)
        try container.encodeIfPresent(iconSlug, forKey: .iconSlug)
        try container.encode(keepAlivePolicy, forKey: .keepAlivePolicy)
        try container.encode(checkIntervalSeconds, forKey: .checkIntervalSeconds)
        try container.encode(idleCoolSeconds, forKey: .idleCoolSeconds)
        try container.encodeIfPresent(lastSelectedAt, forKey: .lastSelectedAt)
        try container.encode(openExternalLinks, forKey: .openExternalLinks)
        try container.encode(allowedHostSuffixes, forKey: .allowedHostSuffixes)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    /// Backcompat for legacy accounts.json files written before `iconSource` existed.
    /// Maps `iconKind` + `iconValue` onto the closest modern source.
    static func migrateIconSource(
        stored: AccountIconSource?,
        iconKind: AccountIconKind,
        iconValue: String?
    ) -> AccountIconSource {
        if let stored { return stored }
        switch iconKind {
        case .monogram: return .monogram
        case .sfSymbol: return .sfSymbol
        case .customImage:
            // Older J-SOCIAL writes used `"profile"` and `"service"` discriminators;
            // anything else (e.g. legacy numeric ids) is treated as a user-imported image.
            switch iconValue {
            case "profile": return .profilePicture
            case "service": return .serviceIcon
            default: return .customImage
            }
        }
    }
}
