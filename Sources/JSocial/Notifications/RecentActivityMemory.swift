import Foundation

/// Salted hashes of the newest activity lines already acknowledged (sender or id
/// together with the preview), so a row that leaves the page list and comes back is
/// not news. Lines without a preview are never kept: they cannot tell an old message
/// from a new one.
struct RecentActivityMemory: Equatable, Sendable {
    /// About two full Gmail list pages; under 2 KB per account in `accounts.json`.
    static let capacity = 100

    private static let header = "ra1"
    private static let previewLimit = 64

    static let empty = RecentActivityMemory(hashes: [])

    /// Newest first.
    private var hashes: [String]

    var isEmpty: Bool { hashes.isEmpty }

    private init(hashes: [String]) {
        self.hashes = hashes
    }

    /// Returns nil when `stored` is not in this format.
    init?(stored: String) {
        let lines = stored.split(separator: "\n")
        guard lines.first == Self.header[...] else { return nil }
        hashes = lines.dropFirst().map(String.init)
    }

    var stored: String {
        ([Self.header] + hashes).joined(separator: "\n")
    }

    func knows(_ line: String, salt: String) -> Bool {
        guard let hash = Self.lineHash(line, salt: salt) else { return false }
        return hashes.contains(hash)
    }

    /// The lines of `activityKey` become the newest entries, in their order.
    func remembering(_ activityKey: String, salt: String) -> RecentActivityMemory {
        var fresh: [String] = []
        for line in activityKey.split(whereSeparator: \.isNewline) {
            guard let hash = Self.lineHash(String(line), salt: salt),
                  !fresh.contains(hash)
            else { continue }
            fresh.append(hash)
        }
        let kept = hashes.filter { !fresh.contains($0) }
        return RecentActivityMemory(hashes: Array((fresh + kept).prefix(Self.capacity)))
    }

    private static func lineHash(_ line: String, salt: String) -> String? {
        let parsed = UnreadNotifyPolicy.parseActivityLine(line)
        guard let identity = parsed.identity else { return nil }
        let preview = UnreadNotifyPolicy.normalizePreview(parsed.preview)
        guard !preview.isEmpty else { return nil }
        return ActivityFingerprint.hash(salt + identity + "\u{1F}" + preview.prefix(previewLimit))
    }
}
