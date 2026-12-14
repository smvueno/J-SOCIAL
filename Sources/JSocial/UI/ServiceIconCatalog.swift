import Foundation

/// Built-in SF Symbols ship with macOS and are free to use in Apple-platform apps.
/// See: https://developer.apple.com/sf-symbols/
enum ServiceIconCatalog {
    static let sfSymbolChoices: [String] = [
        "message.fill",
        "bubble.left.and.bubble.right.fill",
        "camera.fill",
        "photo.fill",
        "envelope.fill",
        "phone.fill",
        "video.fill",
        "person.2.fill",
        "briefcase.fill",
        "cart.fill",
        "calendar",
        "bell.fill",
        "globe",
        "link",
        "star.fill",
        "heart.fill",
        "house.fill",
        "building.2.fill",
        "tray.full.fill",
        "paperplane.fill",
    ]

    static func defaultSymbol(
        for recipeID: String,
        catalog: RecipeCatalog = .shared
    ) -> String {
        catalog.recipe(id: recipeID).iconSymbol
    }

    static func defaultMonogram(
        for recipeID: String,
        shortLabel: String,
        catalog: RecipeCatalog = .shared
    ) -> String {
        let recipe = catalog.recipe(id: recipeID)
        if recipe.id == RecipeID.custom || recipe.monogram.isEmpty {
            let prefix = String(shortLabel.prefix(2)).uppercased()
            return prefix.isEmpty ? recipe.monogram : prefix
        }
        return recipe.monogram
    }
}
