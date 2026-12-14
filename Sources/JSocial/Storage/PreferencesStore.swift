import Combine
import Foundation

final class PreferencesStore: ObservableObject, @unchecked Sendable {
    static let shared = PreferencesStore(createIfMissing: true)

    private let lock = NSLock()
    private let fileURL: URL?
    private let fileManager: FileManager
    private var cached: AppPreferences

    var current: AppPreferences {
        lock.lock()
        defer { lock.unlock() }
        return cached
    }

    init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default,
        createIfMissing: Bool = false
    ) {
        self.fileManager = fileManager
        self.fileURL = fileURL ?? (try? AppPaths.preferencesFileURL(fileManager: fileManager))
        if let url = self.fileURL,
           fileManager.fileExists(atPath: url.path),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(AppPreferences.self, from: data)
        {
            self.cached = decoded
        } else {
            self.cached = .default
            if let url = self.fileURL, fileManager.fileExists(atPath: url.path) {
                let backup = url.deletingLastPathComponent()
                    .appendingPathComponent("\(url.lastPathComponent).corrupt-\(Int(Date().timeIntervalSince1970))")
                try? fileManager.moveItem(at: url, to: backup)
            }
            if createIfMissing, let url = self.fileURL {
                try? Self.write(cached, to: url, fileManager: fileManager)
            }
        }
        Self.scheduleAppearanceApply(self.cached.appearance)
    }

    func reload() {
        guard let url = fileURL,
              fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(AppPreferences.self, from: data)
        else { return }
        lock.lock()
        cached = decoded
        lock.unlock()
        notifyChange()
        Self.scheduleAppearanceApply(decoded.appearance)
    }

    func save(_ preferences: AppPreferences) throws {
        guard let url = fileURL else { return }
        try Self.write(preferences, to: url, fileManager: fileManager)
        lock.lock()
        cached = preferences
        lock.unlock()
        notifyChange()
        Self.scheduleAppearanceApply(preferences.appearance)
    }

    private func notifyChange() {
        DispatchQueue.main.async { [weak self] in
            self?.objectWillChange.send()
        }
    }

    private static func scheduleAppearanceApply(_ appearance: AppearancePreference) {
        DispatchQueue.main.async {
            appearance.applyToApplication()
        }
    }

    private static func write(
        _ preferences: AppPreferences,
        to url: URL,
        fileManager: FileManager
    ) throws {
        let directory = url.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(preferences)
        try data.write(to: url, options: [.atomic])
    }
}
