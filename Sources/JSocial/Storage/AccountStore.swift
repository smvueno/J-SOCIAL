import Foundation

struct AccountsDocument: Codable, Equatable, Sendable {
    var accounts: [Account]
}

@MainActor
@Observable
final class AccountStore {
    private let fileURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private(set) var accounts: [Account] = []

    init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default
    ) throws {
        self.fileManager = fileManager
        self.fileURL = try fileURL ?? AppPaths.accountsFileURL(fileManager: fileManager)
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder.dateEncodingStrategy = .secondsSince1970
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .secondsSince1970
        try loadOrSeed()
    }

    func account(id: UUID) -> Account? {
        accounts.first { $0.id == id }
    }

    func orderedAccounts() -> [Account] {
        accounts.sorted {
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            return $0.shortLabel.localizedCaseInsensitiveCompare($1.shortLabel) == .orderedAscending
        }
    }

    func add(_ account: Account) throws {
        accounts.append(account)
        try save()
        scheduleServiceIconFetchIfNeeded(for: account)
    }

    func update(_ account: Account) throws {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else {
            throw AccountStoreError.accountNotFound(account.id)
        }
        let previousSource = accounts[index].iconSource
        let previousSlug = accounts[index].iconSlug
        var updated = account
        updated.updatedAt = Date()
        accounts[index] = updated
        try save()
        // Re-fetch when toggling back to Service icon or swapping to a new recipe slug.
        if updated.iconSource == .serviceIcon,
           updated.iconSlug != nil,
           updated.iconSource != previousSource || updated.iconSlug != previousSlug {
            scheduleServiceIconFetchIfNeeded(for: updated)
        }
    }

    func delete(id: UUID) throws {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else {
            throw AccountStoreError.accountNotFound(id)
        }
        accounts.remove(at: index)
        try save()
        AccountIconStore.deleteAllIcons(for: id, fileManager: fileManager)
    }

    func nextSortOrder() -> Int {
        (accounts.map(\.sortOrder).max() ?? -1) + 1
    }

    /// Kick off a service-icon fetch for every account that uses a slug
    /// whose PNG isn't in the shared cache yet. The slug cache is
    /// shared across accounts, so the first account of a service warms
    /// it for every later one.
    func scheduleMissingServiceIconFetches() {
        for account in accounts where account.iconSource == .serviceIcon {
            // Re-seed `iconSlug` from the recipe when it's missing — handles
            // accounts created before a recipe added `iconSlug` (or a recipe
            // was updated to add one).
            var snapshot = account
            if snapshot.iconSlug?.isEmpty != false,
               let slug = RecipeCatalog.shared.recipe(id: snapshot.recipeID).iconSlug,
               !slug.isEmpty
            {
                snapshot.iconSlug = slug
                try? update(snapshot)
            }
            guard let slug = snapshot.iconSlug, !slug.isEmpty else { continue }
            if ServiceIconFetcher.shared.isReady(slug: slug) { continue }
            scheduleServiceIconFetchIfNeeded(for: snapshot)
        }
    }

    func replaceAll(_ accounts: [Account]) throws {
        self.accounts = accounts
        try save()
    }

    /// Applies a SwiftUI-style move, renumbers contiguous `sortOrder` values `0…n-1`, and saves once.
    /// No-op (no disk write) when the move leaves order unchanged.
    func reorderAccounts(fromOffsets source: IndexSet, toOffset destination: Int) throws {
        guard !source.isEmpty else { return }
        var ordered = orderedAccounts()
        let beforeIDs = ordered.map(\.id)
        ordered.move(fromOffsets: source, toOffset: destination)
        let afterIDs = ordered.map(\.id)
        guard afterIDs != beforeIDs else { return }

        let now = Date()
        for index in ordered.indices {
            ordered[index].sortOrder = index
            ordered[index].updatedAt = now
        }
        try replaceAll(ordered)
    }

    func reload() throws {
        try loadOrSeed()
    }

    // MARK: - Persistence

    private func loadOrSeed() throws {
        if !fileManager.fileExists(atPath: fileURL.path) {
            accounts = Self.seedAccounts()
            try save()
            return
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let document = try decoder.decode(AccountsDocument.self, from: data)
            accounts = document.accounts
        } catch {
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("\(fileURL.lastPathComponent).corrupt-\(Int(Date().timeIntervalSince1970))")
            try fileManager.moveItem(at: fileURL, to: backup)
            accounts = Self.seedAccounts()
            try save()
        }
    }

    private func save() throws {
        let directory = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let document = AccountsDocument(accounts: accounts)
        let data = try encoder.encode(document)
        try data.write(to: fileURL, options: [.atomic])
    }

    nonisolated static func seedAccounts(now: Date = Date()) -> [Account] {
        let catalog = RecipeCatalog.shared
        let ig = catalog.recipe(id: RecipeID.instagram)
        let wa = catalog.recipe(id: RecipeID.whatsApp)
        return [
            Account(
                recipeID: RecipeID.instagram,
                shortLabel: "Client A",
                defaultURL: ig.startURL,
                sortOrder: 0,
                iconSlug: ig.iconSlug,
                createdAt: now,
                updatedAt: now
            ),
            Account(
                recipeID: RecipeID.instagram,
                shortLabel: "Client B",
                defaultURL: ig.startURL,
                sortOrder: 1,
                iconSlug: ig.iconSlug,
                createdAt: now,
                updatedAt: now
            ),
            Account(
                recipeID: RecipeID.whatsApp,
                shortLabel: "Bookings",
                defaultURL: wa.startURL,
                sortOrder: 2,
                iconSlug: wa.iconSlug,
                createdAt: now,
                updatedAt: now
            ),
        ]
    }
}

enum AccountStoreError: Error, Equatable {
    case accountNotFound(UUID)
    case invalidDraft
    case invalidIcon
}

extension AccountStore {
    /// Spawn an async task that downloads the service icon (Simple Icons CDN)
    /// into the shared slug cache. Per-account files are gone — the dock
    /// reads straight from the slug cache, so there's nothing to write on
    /// the account itself. Failures are silent; monogram stays as the
    /// fallback so the dock still renders.
    func scheduleServiceIconFetchIfNeeded(for account: Account) {
        guard account.iconSource == .serviceIcon,
              account.iconSlug?.isEmpty == false
        else { return }
        let snapshot = account
        Task { [weak self] in
            guard self != nil else { return }
            _ = await ServiceIconFetcher.shared.fetchIcon(for: snapshot)
        }
    }
}
