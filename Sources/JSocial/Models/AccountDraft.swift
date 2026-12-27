import Foundation

struct AccountDraft: Equatable, Sendable {
    var recipeID: String
    var shortLabel: String
    var defaultURLString: String
    var iconKind: AccountIconKind
    var iconValue: String?
    /// Where the icon comes from. Recipes with `profilePicture: true` default to
    /// `.profilePicture`; else `.serviceIcon` when a slug exists, else `.monogram`.
    var iconSource: AccountIconSource
    /// Simple Icons CDN slug override (editable). Empty → recipe default.
    var iconSlugText: String
    var pendingIconFileURL: URL?
    var hasStoredCustomIcon: Bool
    var keepAlivePolicy: AccountKeepAlivePolicy
    var checkIntervalSeconds: Int
    var idleCoolSeconds: Int
    var isMuted: Bool
    var openExternalLinks: Bool
    /// True on a new account until the user picks a service.
    var needsServiceChoice = false

    static func defaultIconSource(for recipe: Recipe) -> AccountIconSource {
        if recipe.profilePicture { return .profilePicture }
        if recipe.iconSlug != nil { return .serviceIcon }
        return .monogram
    }

    static func new(
        recipeID: String = RecipeID.instagram,
        catalog: RecipeCatalog = .shared,
        preferences: AppPreferences = PreferencesStore.shared.current
    ) -> AccountDraft {
        let recipe = catalog.recipe(id: recipeID)
        let life = recipe.defaults
        let source = defaultIconSource(for: recipe)
        let (kind, value) = iconKindAndValue(for: source)
        return AccountDraft(
            recipeID: recipe.id,
            shortLabel: "",
            defaultURLString: recipe.startURL.absoluteString,
            iconKind: kind,
            iconValue: value,
            iconSource: source,
            iconSlugText: recipe.iconSlug ?? "",
            pendingIconFileURL: nil,
            hasStoredCustomIcon: false,
            keepAlivePolicy: life.keepAlive ?? preferences.defaultKeepAlivePolicy,
            checkIntervalSeconds: AccountKeepAliveLimits.clampInterval(
                life.checkIntervalSeconds ?? preferences.defaultCheckIntervalSeconds
            ),
            idleCoolSeconds: AccountKeepAliveLimits.clampIdleCool(
                life.idleCoolSeconds ?? preferences.defaultIdleCoolSeconds
            ),
            isMuted: false,
            openExternalLinks: recipe.openExternalLinks
        )
    }

    private static func iconKindAndValue(for source: AccountIconSource) -> (AccountIconKind, String?) {
        switch source {
        case .profilePicture: (.customImage, "profile")
        case .serviceIcon: (.customImage, "service")
        case .monogram: (.monogram, nil)
        case .customImage, .sfSymbol: (.customImage, nil)
        }
    }

    /// A new account with no service picked yet; nothing is valid until `chooseService`.
    static func blank(
        catalog: RecipeCatalog = .shared,
        preferences: AppPreferences = PreferencesStore.shared.current
    ) -> AccountDraft {
        var draft = new(catalog: catalog, preferences: preferences)
        draft.shortLabel = ""
        draft.defaultURLString = ""
        draft.needsServiceChoice = true
        return draft
    }

    /// The service that opens any website has no useful start page of its own.
    static func needsWebAddress(recipeID: String) -> Bool {
        recipeID == RecipeID.custom
    }

    /// `base`, or `base 2`, `base 3`… when that name is already used (case and spaces ignored).
    static func uniqueLabel(_ base: String, existingLabels: [String]) -> String {
        let taken = Set(existingLabels.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        guard taken.contains(base.lowercased()) else { return base }
        var number = 2
        while taken.contains("\(base) \(number)".lowercased()) { number += 1 }
        return "\(base) \(number)"
    }

    /// Picks the service for a new account and fills in everything else from it,
    /// so the draft can be saved straight away (Custom still needs a web address).
    /// A name or icon the user changed is kept.
    mutating func chooseService(
        _ newRecipeID: String,
        existingLabels: [String],
        catalog: RecipeCatalog = .shared,
        preferences: AppPreferences = PreferencesStore.shared.current
    ) {
        let previous = catalog.recipe(id: recipeID)
        let recipe = catalog.recipe(id: newRecipeID)
        let nameIsAutomatic = needsServiceChoice
            || trimmedShortLabel.isEmpty
            || trimmedShortLabel == Self.uniqueLabel(previous.displayName, existingLabels: existingLabels)
        let iconIsAutomatic = needsServiceChoice
            || iconSource == Self.defaultIconSource(for: previous)
            || (iconSource == .serviceIcon && recipe.iconSlug == nil)
            || (iconSource == .profilePicture && !recipe.profilePicture)

        recipeID = recipe.id
        needsServiceChoice = false
        applyRecipeDefaults(catalog: catalog, preferences: preferences)
        if Self.needsWebAddress(recipeID: recipe.id) {
            defaultURLString = ""
        }
        if nameIsAutomatic {
            shortLabel = Self.uniqueLabel(recipe.displayName, existingLabels: existingLabels)
        }
        if iconIsAutomatic {
            iconSource = Self.defaultIconSource(for: recipe)
            (iconKind, iconValue) = Self.iconKindAndValue(for: iconSource)
        }
    }

    static func from(_ account: Account) -> AccountDraft {
        let recipeSlug = RecipeCatalog.shared.recipe(id: account.recipeID).iconSlug ?? ""
        return AccountDraft(
            recipeID: account.recipeID,
            shortLabel: account.shortLabel,
            defaultURLString: account.defaultURL.absoluteString,
            iconKind: account.iconKind,
            iconValue: account.iconValue,
            iconSource: account.iconSource,
            iconSlugText: account.iconSlug ?? recipeSlug,
            pendingIconFileURL: nil,
            hasStoredCustomIcon: account.iconKind == .customImage
                && AccountIconStore.hasCustomIcon(for: account.id),
            keepAlivePolicy: account.keepAlivePolicy,
            checkIntervalSeconds: AccountKeepAliveLimits.clampInterval(account.checkIntervalSeconds),
            idleCoolSeconds: AccountKeepAliveLimits.clampIdleCool(account.idleCoolSeconds),
            isMuted: account.isMuted,
            openExternalLinks: account.openExternalLinks
        )
    }

    var trimmedShortLabel: String {
        shortLabel.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedIconSlug: String? {
        let raw = iconSlugText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return raw.isEmpty ? nil : raw
    }

    /// Slug stored on the account when Dock icon = Service icon.
    func resolvedIconSlug(catalog: RecipeCatalog = .shared) -> String? {
        guard iconSource == .serviceIcon else { return nil }
        return trimmedIconSlug ?? catalog.recipe(id: recipeID).iconSlug?.lowercased()
    }

    /// Whether the typed address begins with a scheme such as `https://`. A `://` later on,
    /// for example inside a query string, does not count.
    private var typedScheme: Bool {
        defaultURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefixMatch(of: /[A-Za-z][A-Za-z0-9+.\-]*:\/\//) != nil
    }

    /// The typed address, with https:// added when the user left it out.
    private var typedWebAddress: String {
        let raw = defaultURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty || typedScheme ? raw : "https://" + raw
    }

    func validatedURL(catalog: RecipeCatalog = .shared) -> URL? {
        let addsScheme = !typedScheme
        guard let url = URL(string: typedWebAddress),
              !addsScheme || url.host()?.contains(".") == true,
              AccountWebViewManager.isPersistable(url, recipeID: recipeID, catalog: catalog)
        else {
            return nil
        }
        return url
    }

    func resolvedIconValue(catalog: RecipeCatalog = .shared) -> String? {
        switch iconKind {
        case .monogram:
            nil
        case .sfSymbol:
            iconValue ?? ServiceIconCatalog.defaultSymbol(for: recipeID, catalog: catalog)
        case .customImage:
            iconValue
        }
    }

    var clampedCheckIntervalSeconds: Int {
        AccountKeepAliveLimits.clampInterval(checkIntervalSeconds)
    }

    var clampedIdleCoolSeconds: Int {
        AccountKeepAliveLimits.clampIdleCool(idleCoolSeconds)
    }

    var isValid: Bool {
        problems.isEmpty
    }

    /// Everything that keeps Save disabled, in the order the fields appear.
    /// Service icon and Profile picture images arrive after saving, so they never block it.
    var problems: [AccountDraftProblem] {
        if needsServiceChoice {
            return [.missingService]
        }
        var found: [AccountDraftProblem] = []
        if trimmedShortLabel.isEmpty {
            found.append(.missingShortLabel)
        }
        if let urlProblem = startURLProblem {
            found.append(urlProblem)
        }
        if iconSource == .serviceIcon, let slug = trimmedIconSlug, !ServiceIconSlug.isValid(slug) {
            found.append(.invalidIconSlug)
        }
        if iconSource == .customImage, pendingIconFileURL == nil, !hasStoredCustomIcon {
            found.append(.missingCustomImage)
        }
        return found
    }

    private var startURLProblem: AccountDraftProblem? {
        guard validatedURL() == nil else { return nil }
        guard let url = URL(string: typedWebAddress),
              url.host()?.contains(".") == true || typedScheme,
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              url.host != nil
        else { return .invalidStartURL }
        return .startURLNotAllowed
    }

    mutating func applyRecipeDefaults(
        catalog: RecipeCatalog = .shared,
        preferences: AppPreferences = PreferencesStore.shared.current
    ) {
        let recipe = catalog.recipe(id: recipeID)
        defaultURLString = recipe.startURL.absoluteString
        openExternalLinks = recipe.openExternalLinks
        iconSlugText = recipe.iconSlug ?? ""
        let life = recipe.defaults
        keepAlivePolicy = life.keepAlive ?? preferences.defaultKeepAlivePolicy
        checkIntervalSeconds = AccountKeepAliveLimits.clampInterval(
            life.checkIntervalSeconds ?? preferences.defaultCheckIntervalSeconds
        )
        idleCoolSeconds = AccountKeepAliveLimits.clampIdleCool(
            life.idleCoolSeconds ?? preferences.defaultIdleCoolSeconds
        )
        if iconKind == .sfSymbol {
            iconValue = recipe.iconSymbol
        }
    }
}

enum AccountDraftProblem: Equatable, Sendable {
    case missingService
    case missingShortLabel
    case invalidStartURL
    case startURLNotAllowed
    case invalidIconSlug
    case missingCustomImage

    var hint: String {
        switch self {
        case .missingService:
            "Pick a service."
        case .missingShortLabel:
            "Enter a name, like Work or Personal."
        case .invalidStartURL:
            "Enter a web address, like example.com"
        case .startURLNotAllowed:
            "This address does not open the service. Use the address you sign in at."
        case .invalidIconSlug:
            "Icon names use only lowercase letters, digits and _, like gmail."
        case .missingCustomImage:
            "Choose an image, or pick another icon."
        }
    }
}
