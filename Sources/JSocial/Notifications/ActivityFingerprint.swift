import CryptoKit
import Foundation

/// Salted, text-free summary of an activity baseline: enough to tell whether a
/// readable line is already known after a restart, without storing sender or preview.
struct ActivityFingerprint: Equatable, Sendable {
    private struct Entry: Equatable, Sendable {
        var identityHash: String
        var hasID: Bool
        var previewLength: Int
        var previewHash: String
    }

    private static let header = "fp1"

    static let empty = ActivityFingerprint(entries: [])

    private var entries: [Entry]

    var lineCount: Int { entries.count }

    private init(entries: [Entry]) {
        self.entries = entries
    }

    init(activityKey: String, salt: String) {
        var seen = Set<String>()
        var built: [Entry] = []
        for line in activityKey.split(whereSeparator: \.isNewline) {
            let parsed = UnreadNotifyPolicy.parseActivityLine(String(line))
            guard let identity = parsed.identity else { continue }
            let identityHash = Self.hash(salt + identity)
            guard seen.insert(identityHash).inserted else { continue }
            let preview = UnreadNotifyPolicy.normalizePreview(parsed.preview)
            built.append(
                Entry(
                    identityHash: identityHash,
                    hasID: parsed.id != nil,
                    previewLength: preview.count,
                    previewHash: Self.hash(salt + preview)
                )
            )
        }
        entries = built
    }

    /// Returns nil when `stored` is not a fingerprint (e.g. a legacy readable baseline).
    init?(stored: String) {
        let lines = stored.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.first == Self.header[...] else { return nil }
        entries = lines.dropFirst().compactMap { line in
            let parts = line.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 4,
                  parts[1] == "0" || parts[1] == "1",
                  let length = Int(parts[2])
            else { return nil }
            return Entry(
                identityHash: String(parts[0]),
                hasID: parts[1] == "1",
                previewLength: length,
                previewHash: String(parts[3])
            )
        }
    }

    var stored: String {
        ([Self.header] + entries.map {
            "\($0.identityHash):\($0.hasID ? 1 : 0):\($0.previewLength):\($0.previewHash)"
        }).joined(separator: "\n")
    }

    /// True when `line` is already covered: same id, or a preview that only
    /// extends (or, after a restart, shortens) the remembered one.
    func knows(_ line: String, salt: String) -> Bool {
        let parsed = UnreadNotifyPolicy.parseActivityLine(line)
        guard let identity = parsed.identity else { return false }
        let identityHash = Self.hash(salt + identity)
        guard let entry = entries.first(where: { $0.identityHash == identityHash }) else {
            return false
        }
        if entry.hasID, parsed.id != nil { return true }
        if entry.previewLength == 0 { return true }
        let preview = UnreadNotifyPolicy.normalizePreview(parsed.preview)
        if preview.count < entry.previewLength { return true }
        return Self.hash(salt + String(preview.prefix(entry.previewLength))) == entry.previewHash
    }

    /// Union by identity; `self` wins on conflict and keeps its order first.
    func merging(_ other: ActivityFingerprint) -> ActivityFingerprint {
        let known = Set(entries.map(\.identityHash))
        return ActivityFingerprint(
            entries: entries + other.entries.filter { !known.contains($0.identityHash) }
        )
    }

    private static func hash(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .prefix(8)
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
