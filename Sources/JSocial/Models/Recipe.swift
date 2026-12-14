import Foundation

enum RecipeID {
    static let instagram = "instagram"
    static let whatsApp = "whatsApp"
    static let gmail = "gmail"
    static let custom = "custom"
}

enum RecipeUserAgentKind: String, Codable, Sendable, Equatable {
    case safari
    case chrome
    case custom
}

enum RecipeContentMode: String, Codable, Sendable, Equatable {
    case desktop
    case mobile
}

struct UnreadRecipe: Codable, Equatable, Sendable, Hashable {
    var titleRegex: String?
    var selectors: [String]

    init(titleRegex: String? = nil, selectors: [String] = []) {
        self.titleRegex = titleRegex
        self.selectors = selectors
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        titleRegex = try c.decodeIfPresent(String.self, forKey: .titleRegex)
        selectors = try c.decodeIfPresent([String].self, forKey: .selectors) ?? []
    }
}

/// Suggested keep-alive / intervals for new accounts (user can override).
struct RecipeLifecycleDefaults: Codable, Equatable, Sendable, Hashable {
    var keepAlive: AccountKeepAlivePolicy?
    var checkIntervalSeconds: Int?
    var idleCoolSeconds: Int?

    init(
        keepAlive: AccountKeepAlivePolicy? = nil,
        checkIntervalSeconds: Int? = nil,
        idleCoolSeconds: Int? = nil
    ) {
        self.keepAlive = keepAlive
        self.checkIntervalSeconds = checkIntervalSeconds
        self.idleCoolSeconds = idleCoolSeconds
    }
}

struct Recipe: Codable, Equatable, Sendable, Identifiable, Hashable {
    var schemaVersion: Int
    var id: String
    var displayName: String
    var groupId: String
    var startURL: URL
    var userAgent: RecipeUserAgentKind
    var customUserAgent: String?
    var preferredContentMode: RecipeContentMode
    var prepareMediaCapture: Bool
    var hideWebAuthn: Bool
    var rejectHostSuffixes: [String]
    var openExternalLinks: Bool
    var allowedHostSuffixes: [String]
    var iconSymbol: String
    var monogram: String
    /// Simple Icons slug used by the auto-fetched service icon (e.g. `"instagram"`).
    /// `nil` means no automatic icon (custom services fall back to monogram).
    var iconSlug: String?
    /// When true, the recipe ships a `profilePicture.js` that can capture the
    /// logged-in user's avatar via the `jsocialProfile` bridge.
    var profilePicture: Bool
    /// Optional per-recipe minimum image size (bytes). Global floor stays 1200.
    var minProfilePictureBytes: Int?
    /// When true (default), background unread checks load `Account.defaultURL` (inbox/start)
    /// instead of Resume URL (`lastURL`). Opt out for sites that must probe in place.
    var unreadCheckUsesStartURL: Bool
    /// When set, leaving an account applies recipe leave mode (`visibility` /
    /// `stay` / `navigateToList` / `none`). Missing / nil = off.
    var leaveOpenConversation: LeaveOpenConversationConfig?
    var unread: UnreadRecipe
    var defaults: RecipeLifecycleDefaults

    init(
        schemaVersion: Int = 1,
        id: String,
        displayName: String,
        groupId: String,
        startURL: URL,
        userAgent: RecipeUserAgentKind,
        customUserAgent: String? = nil,
        preferredContentMode: RecipeContentMode = .mobile,
        prepareMediaCapture: Bool = false,
        hideWebAuthn: Bool = true,
        rejectHostSuffixes: [String] = [],
        openExternalLinks: Bool = true,
        allowedHostSuffixes: [String] = [],
        iconSymbol: String,
        monogram: String,
        iconSlug: String? = nil,
        profilePicture: Bool = false,
        minProfilePictureBytes: Int? = nil,
        unreadCheckUsesStartURL: Bool = true,
        leaveOpenConversation: LeaveOpenConversationConfig? = nil,
        unread: UnreadRecipe = UnreadRecipe(),
        defaults: RecipeLifecycleDefaults = RecipeLifecycleDefaults()
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.displayName = displayName
        self.groupId = groupId
        self.startURL = startURL
        self.userAgent = userAgent
        self.customUserAgent = customUserAgent
        self.preferredContentMode = preferredContentMode
        self.prepareMediaCapture = prepareMediaCapture
        self.hideWebAuthn = hideWebAuthn
        self.rejectHostSuffixes = rejectHostSuffixes
        self.openExternalLinks = openExternalLinks
        self.allowedHostSuffixes = allowedHostSuffixes
        self.iconSymbol = iconSymbol
        self.monogram = monogram
        self.iconSlug = iconSlug
        self.profilePicture = profilePicture
        self.minProfilePictureBytes = minProfilePictureBytes
        self.unreadCheckUsesStartURL = unreadCheckUsesStartURL
        self.leaveOpenConversation = leaveOpenConversation
        self.unread = unread
        self.defaults = defaults
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        id = try c.decode(String.self, forKey: .id)
        displayName = try c.decode(String.self, forKey: .displayName)
        groupId = try c.decodeIfPresent(String.self, forKey: .groupId) ?? AccountGroup.customID
        startURL = try c.decode(URL.self, forKey: .startURL)
        userAgent = try c.decodeIfPresent(RecipeUserAgentKind.self, forKey: .userAgent) ?? .safari
        customUserAgent = try c.decodeIfPresent(String.self, forKey: .customUserAgent)
        preferredContentMode = try c.decodeIfPresent(RecipeContentMode.self, forKey: .preferredContentMode) ?? .mobile
        prepareMediaCapture = try c.decodeIfPresent(Bool.self, forKey: .prepareMediaCapture) ?? false
        hideWebAuthn = try c.decodeIfPresent(Bool.self, forKey: .hideWebAuthn) ?? true
        rejectHostSuffixes = try c.decodeIfPresent([String].self, forKey: .rejectHostSuffixes) ?? []
        openExternalLinks = try c.decodeIfPresent(Bool.self, forKey: .openExternalLinks) ?? true
        allowedHostSuffixes = try c.decodeIfPresent([String].self, forKey: .allowedHostSuffixes) ?? []
        iconSymbol = try c.decodeIfPresent(String.self, forKey: .iconSymbol) ?? "globe"
        monogram = try c.decodeIfPresent(String.self, forKey: .monogram) ?? "??"
        iconSlug = try c.decodeIfPresent(String.self, forKey: .iconSlug)
        profilePicture = try c.decodeIfPresent(Bool.self, forKey: .profilePicture) ?? false
        minProfilePictureBytes = try c.decodeIfPresent(Int.self, forKey: .minProfilePictureBytes)
        unreadCheckUsesStartURL = try c.decodeIfPresent(Bool.self, forKey: .unreadCheckUsesStartURL) ?? true
        leaveOpenConversation = try c.decodeIfPresent(
            LeaveOpenConversationConfig.self,
            forKey: .leaveOpenConversation
        )
        unread = try c.decodeIfPresent(UnreadRecipe.self, forKey: .unread) ?? UnreadRecipe()
        defaults = try c.decodeIfPresent(RecipeLifecycleDefaults.self, forKey: .defaults)
            ?? RecipeLifecycleDefaults()
    }

    /// In-process defaults when bundle JSON is missing (tests / broken resource copy).
    static let factoryDefaults: [Recipe] = [
        Recipe(
            id: RecipeID.instagram,
            displayName: "Instagram",
            groupId: AccountGroup.instagramID,
            startURL: URL(string: "https://www.instagram.com/direct/inbox/")!,
            userAgent: .safari,
            iconSymbol: "camera.fill",
            monogram: "IG",
            iconSlug: "instagram",
            profilePicture: true,
            leaveOpenConversation: LeaveOpenConversationConfig(mode: .stay),
            unread: UnreadRecipe(titleRegex: #"^\((\d+)\)"#),
            defaults: RecipeLifecycleDefaults(
                keepAlive: .smartWarm,
                checkIntervalSeconds: 300,
                idleCoolSeconds: 1_800
            )
        ),
        Recipe(
            id: RecipeID.whatsApp,
            displayName: "WhatsApp",
            groupId: AccountGroup.messagesID,
            startURL: URL(string: "https://web.whatsapp.com/")!,
            userAgent: .chrome,
            preferredContentMode: .desktop,
            prepareMediaCapture: true,
            iconSymbol: "message.fill",
            monogram: "WA",
            iconSlug: "whatsapp",
            profilePicture: true,
            leaveOpenConversation: LeaveOpenConversationConfig(mode: .visibility),
            unread: UnreadRecipe(
                titleRegex: #"^\((\d+)\)"#,
                selectors: [
                    "span[aria-label*='unread message']",
                    "[data-testid='icon-unread-count']",
                ]
            ),
            defaults: RecipeLifecycleDefaults(
                keepAlive: .smartWarm,
                checkIntervalSeconds: 300,
                idleCoolSeconds: 1_800
            )
        ),
        Recipe(
            id: RecipeID.gmail,
            displayName: "Gmail",
            groupId: AccountGroup.googleID,
            startURL: URL(string: "https://mail.google.com/mail/")!,
            userAgent: .safari,
            preferredContentMode: .desktop,
            hideWebAuthn: true,
            rejectHostSuffixes: ["workspace.google.com"],
            allowedHostSuffixes: ["accounts.google.com", "myaccount.google.com"],
            iconSymbol: "envelope.fill",
            monogram: "GM",
            iconSlug: "gmail",
            profilePicture: true,
            minProfilePictureBytes: 8_000,
            unread: UnreadRecipe(),
            defaults: RecipeLifecycleDefaults(
                keepAlive: .scheduledCheck,
                checkIntervalSeconds: 600,
                idleCoolSeconds: 1_800
            )
        ),
        Recipe(
            id: RecipeID.custom,
            displayName: "Custom",
            groupId: AccountGroup.customID,
            startURL: URL(string: "https://example.com/")!,
            userAgent: .chrome,
            iconSymbol: "globe",
            monogram: "CU",
            defaults: RecipeLifecycleDefaults(
                keepAlive: .smartWarm,
                checkIntervalSeconds: 300,
                idleCoolSeconds: 1_800
            )
        ),
    ]

    static var fallbackCustom: Recipe {
        factoryDefaults.first { $0.id == RecipeID.custom }!
    }
}
