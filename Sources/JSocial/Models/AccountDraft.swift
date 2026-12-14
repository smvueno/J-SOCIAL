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
        let kind: AccountIconKind
        let value: String?
        switch source {
        case .profilePicture:
            kind = .customImage
            value = "profile"
        case .serviceIcon:
            kind = .customImage
            value = "service"
        case .monogram:
            kind = .monogram
            value = nil
        case .customImage, .sfSymbol:
            kind = .customImage
            value = nil
        }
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

    func validatedURL(catalog: RecipeCatalog = .shared) -> URL? {
        let raw = defaultURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw),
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
        guard !trimmedShortLabel.isEmpty, validatedURL() != nil else {
            return false
        }
        if iconSource == .customImage {
            return pendingIconFileURL != nil || hasStoredCustomIcon
        }
        // Service icon and Profile picture fetch asynchronously after save —
        // no image required at submit time.
        return true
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
