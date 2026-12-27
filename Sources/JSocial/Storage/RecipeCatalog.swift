import Foundation

/// A recipe folder that failed validation while scanning bundle / App Support.
struct RecipeLoadIssue: Equatable, Sendable, Identifiable, Hashable {
    var id: String { "\(folder)|\(reason)" }
    let folder: String
    let reason: String
}

/// Bundle recipes + Application Support overlay. Same `id` → overlay wins.
final class RecipeCatalog: @unchecked Sendable {
    static let shared = RecipeCatalog()

    private let lock = NSLock()
    private var byID: [String: Recipe]
    private var issues: [RecipeLoadIssue]
    /// Empty string = looked up and not found.
    private var scriptCache: [String: String] = [:]

    /// Problems found on last load/reload (invalid JSON, folder≠id, missing profile adapter).
    var loadIssues: [RecipeLoadIssue] {
        lock.lock()
        defer { lock.unlock() }
        return issues
    }

    init(
        bundle: Bundle? = nil,
        overlayDirectory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        let built = Self.buildMap(
            bundleRecipes: (bundle ?? Self.bundledResourceBundle())?.url(forResource: "Recipes", withExtension: nil),
            overlay: overlayDirectory ?? (try? AppPaths.recipesDirectoryURL(fileManager: fileManager)),
            fileManager: fileManager
        )
        self.byID = built.map
        self.issues = built.issues
    }

    /// Rescan bundle + App Support overlays (e.g. before Add Account).
    func reload(fileManager: FileManager = .default) {
        let built = Self.buildMap(
            bundleRecipes: Self.bundledResourceBundle()?.url(forResource: "Recipes", withExtension: nil),
            overlay: try? AppPaths.recipesDirectoryURL(fileManager: fileManager),
            fileManager: fileManager
        )
        lock.lock()
        byID = built.map
        issues = built.issues
        scriptCache.removeAll()
        lock.unlock()
    }

    /// Test helper: rebuild from explicit directories (no shared mutation).
    static func make(
        bundleRecipesDirectory: URL?,
        overlayDirectory: URL?,
        fileManager: FileManager = .default
    ) -> RecipeCatalog {
        let built = buildMap(
            bundleRecipes: bundleRecipesDirectory,
            overlay: overlayDirectory,
            fileManager: fileManager
        )
        return RecipeCatalog(preloaded: built.map, issues: built.issues)
    }

    /// Custom, then bundle recipes, then overlay recipes (later wins by id).
    private static func buildMap(
        bundleRecipes: URL?,
        overlay: URL?,
        fileManager: FileManager
    ) -> (map: [String: Recipe], issues: [RecipeLoadIssue]) {
        var map = [RecipeID.custom: Recipe.fallbackCustom]
        var allIssues: [RecipeLoadIssue] = []
        for (directory, scriptFallback) in [(bundleRecipes, nil), (overlay, bundleRecipes)] {
            guard let directory else { continue }
            let loaded = loadRecipes(in: directory, scriptFallback: scriptFallback, fileManager: fileManager)
            for recipe in loaded.recipes { map[recipe.id] = recipe }
            allIssues.append(contentsOf: loaded.issues)
        }
        return (map, allIssues)
    }

    private init(preloaded: [String: Recipe], issues: [RecipeLoadIssue] = []) {
        self.byID = preloaded
        self.issues = issues
    }

    func recipe(id: String) -> Recipe {
        lock.lock()
        defer { lock.unlock() }
        return byID[id] ?? byID[RecipeID.custom] ?? Recipe.fallbackCustom
    }

    var allRecipes: [Recipe] {
        lock.lock()
        defer { lock.unlock() }
        return byID.values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    func rejectsHost(_ host: String, forRecipeID recipeID: String) -> Bool {
        let recipe = recipe(id: recipeID)
        let host = host.lowercased()
        return recipe.rejectHostSuffixes.contains { suffix in
            let s = suffix.lowercased()
            return host == s || host.hasSuffix("." + s)
        }
    }

    /// Shared watch helper + local `unread.js` (App Support overlay wins for recipe script).
    func unreadScriptSource(forRecipeID recipeID: String, fileManager: FileManager = .default) -> String? {
        combinedScript(
            sharedFile: "unread-watch.js",
            recipeFile: "unread.js",
            recipeID: recipeID,
            fileManager: fileManager
        )
    }

    /// Shared profile-picture watch + per-recipe `profilePicture.js` (overlay wins).
    /// Returns `nil` when the recipe hasn't opted into profile-picture capture.
    func profilePictureScriptSource(forRecipeID recipeID: String, fileManager: FileManager = .default) -> String? {
        guard recipe(id: recipeID).profilePicture else { return nil }
        return combinedScript(
            sharedFile: "profile-picture.js",
            recipeFile: "profilePicture.js",
            recipeID: recipeID,
            fileManager: fileManager
        )
    }

    private func combinedScript(
        sharedFile: String,
        recipeFile: String,
        recipeID: String,
        fileManager: FileManager
    ) -> String? {
        let shared = readRecipeScript(folder: "_shared", fileName: sharedFile, fileManager: fileManager) ?? ""
        guard let recipe = readRecipeScript(folder: recipeID, fileName: recipeFile, fileManager: fileManager) else {
            return shared.isEmpty ? nil : shared
        }
        if shared.isEmpty { return recipe }
        return shared + "\n" + recipe
    }

    /// Whether the recipe folder itself has `unread.js` (overlay or bundle), not only the shared watch.
    func hasOwnUnreadScript(forRecipeID recipeID: String, fileManager: FileManager = .default) -> Bool {
        readRecipeScript(folder: recipeID, fileName: "unread.js", fileManager: fileManager) != nil
    }

    /// Optional per-recipe `optimize.js` (experiment / lite patches). Overlay wins.
    func optimizeScriptSource(forRecipeID recipeID: String, fileManager: FileManager = .default) -> String? {
        readRecipeScript(folder: recipeID, fileName: "optimize.js", fileManager: fileManager)
    }

    /// Optional per-recipe `leave.js` (stay away/restore and/or soft navigate hooks). Overlay wins.
    func leaveScriptSource(forRecipeID recipeID: String, fileManager: FileManager = .default) -> String? {
        readRecipeScript(folder: recipeID, fileName: "leave.js", fileManager: fileManager)
    }

    /// Shared helper that loads overlay (App Support) first, falls back to bundle.
    /// Results (including misses) are cached until `reload()`.
    private func readRecipeScript(
        folder: String,
        fileName: String,
        fileManager: FileManager
    ) -> String? {
        let overlay = try? AppPaths.recipesDirectoryURL(fileManager: fileManager)
        let key = "\(overlay?.path ?? "")|\(folder)|\(fileName)"
        lock.lock()
        let cached = scriptCache[key]
        lock.unlock()
        if let cached { return cached.isEmpty ? nil : cached }

        let source = Self.loadRecipeScript(
            overlay: overlay,
            folder: folder,
            fileName: fileName
        )
        lock.lock()
        scriptCache[key] = source ?? ""
        lock.unlock()
        return source
    }

    private static func loadRecipeScript(overlay: URL?, folder: String, fileName: String) -> String? {
        if let overlay {
            let url = overlay
                .appendingPathComponent(folder, isDirectory: true)
                .appendingPathComponent(fileName, isDirectory: false)
            if let source = try? String(contentsOf: url, encoding: .utf8), !source.isEmpty {
                return source
            }
        }
        if let resourceBundle = bundledResourceBundle(),
           let recipes = resourceBundle.url(forResource: "Recipes", withExtension: nil)
        {
            let url = recipes
                .appendingPathComponent(folder, isDirectory: true)
                .appendingPathComponent(fileName, isDirectory: false)
            if let source = try? String(contentsOf: url, encoding: .utf8), !source.isEmpty {
                return source
            }
        }
        return nil
    }

    /// SPM resource bundle without calling `Bundle.module` (which fatalErrors if missing).
    static func bundledResourceBundle() -> Bundle? {
        let name = "JSocial_JSocial.bundle"
        var candidates: [URL] = [
            Bundle.main.bundleURL.appendingPathComponent(name),
            Bundle.main.bundleURL
                .appendingPathComponent("Contents", isDirectory: true)
                .appendingPathComponent("Resources", isDirectory: true)
                .appendingPathComponent(name),
        ]
        if let resourceURL = Bundle.main.resourceURL {
            candidates.append(resourceURL.appendingPathComponent(name))
        }
        if let exeDir = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidates.append(exeDir.appendingPathComponent(name))
        }
        // `swift test`: Bundle.main is the toolchain helper; resources sit next to the `.xctest`.
        var dir = Bundle(for: RecipeCatalog.self).bundleURL
        for _ in 0..<6 {
            candidates.append(dir.appendingPathComponent(name))
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        for url in candidates {
            if let bundle = Bundle(path: url.path) {
                return bundle
            }
        }
        return nil
    }

    /// `scriptFallback`: bundled recipes folder whose scripts an overlay of the same id uses at runtime.
    private static func loadRecipes(
        in directory: URL?,
        scriptFallback: URL?,
        fileManager: FileManager
    ) -> (recipes: [Recipe], issues: [RecipeLoadIssue]) {
        guard let directory else { return ([], []) }
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDir), isDir.boolValue else {
            return ([], [])
        }
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return ([], [])
        }

        let decoder = JSONDecoder()
        var recipes: [Recipe] = []
        var issues: [RecipeLoadIssue] = []
        for folder in contents {
            var folderIsDir: ObjCBool = false
            guard fileManager.fileExists(atPath: folder.path, isDirectory: &folderIsDir),
                  folderIsDir.boolValue
            else { continue }
            let folderName = folder.lastPathComponent
            if folderName == "_shared" { continue }

            let file = folder.appendingPathComponent("recipe.json", isDirectory: false)
            guard fileManager.fileExists(atPath: file.path) else { continue }
            guard let data = try? Data(contentsOf: file) else {
                issues.append(RecipeLoadIssue(folder: folderName, reason: "could not read recipe.json"))
                continue
            }
            let decoded: Recipe
            do {
                decoded = try decoder.decode(Recipe.self, from: data)
            } catch {
                issues.append(
                    RecipeLoadIssue(folder: folderName, reason: "invalid recipe.json: \(describe(error))")
                )
                continue
            }
            var recipe = decoded
            if recipe.id.isEmpty {
                recipe.id = folderName
            } else if recipe.id != folderName {
                issues.append(
                    RecipeLoadIssue(
                        folder: folderName,
                        reason: "id \"\(recipe.id)\" does not match folder name (scripts load from id)"
                    )
                )
            }
            if recipe.profilePicture {
                let pic = folder.appendingPathComponent("profilePicture.js", isDirectory: false)
                let bundled = scriptFallback?
                    .appendingPathComponent(recipe.id, isDirectory: true)
                    .appendingPathComponent("profilePicture.js", isDirectory: false)
                if !fileManager.fileExists(atPath: pic.path),
                   !(bundled.map { fileManager.fileExists(atPath: $0.path) } ?? false)
                {
                    issues.append(
                        RecipeLoadIssue(
                            folder: folderName,
                            reason: "profilePicture: true but profilePicture.js missing"
                        )
                    )
                }
            }
            recipes.append(recipe)
        }
        return (recipes, issues)
    }

    /// Field path and reason from a decoding failure, for Diagnostics.
    private static func describe(_ error: Error) -> String {
        func path(_ keys: [CodingKey]) -> String {
            let text = keys.map { key in
                key.intValue.map { "[\($0)]" } ?? key.stringValue
            }
            .joined(separator: ".")
            .replacingOccurrences(of: ".[", with: "[")
            return text.isEmpty ? "top level" : text
        }
        guard let error = error as? DecodingError else { return error.localizedDescription }
        switch error {
        case .keyNotFound(let key, let context):
            return "\(path(context.codingPath + [key])): missing"
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return "\(path(context.codingPath)): \(context.debugDescription)"
        case .dataCorrupted(let context):
            let underlying = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
            return "\(path(context.codingPath)): \(underlying ?? context.debugDescription)"
        @unknown default:
            return error.localizedDescription
        }
    }
}
