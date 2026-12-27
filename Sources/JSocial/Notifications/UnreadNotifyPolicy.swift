import Foundation

/// Outcome of the activity-map notify path (pure; apply is in `UnreadCoordinator`).
enum ActivityNotifyDecision: Equatable, Sendable {
    /// New activity lines → focus/rich banner.
    case focus
    /// Count↑ with no new lines → schedule deferred weak banner.
    case scheduleWeak
    /// Keep an already-pending weak (do not cancel or reschedule).
    case keepPendingWeak
    /// No banner — cancel any pending weak.
    case silent
}

enum UnreadNotifyPolicy {
    /// Parsed activity line. Optional `id` prefix: `threadId\\tsender=preview`.
    struct ActivityLine: Equatable, Sendable {
        var id: String?
        var sender: String?
        var preview: String?

        /// Stable identity for diffing: id if present, else sender.
        var identity: String? { id ?? sender }
    }

    /// Lines in `next` that were not in `previous` (new chat or changed subtext).
    /// Removals alone → empty. First seed (`previous == nil`) → empty (no banner).
    /// Same-identity preview enrichment (e.g. `Testt` → `Testt — body`) is not “added”.
    static func addedActivityLines(previous: String?, next: String?) -> [String] {
        let nextLines = activityLines(next)
        guard !nextLines.isEmpty else { return [] }
        guard let previous else { return [] }
        let prevLines = activityLines(previous)
        let prevSet = Set(prevLines)
        let prevParsed = prevLines.map(parseActivityLine)
        return nextLines.filter { line in
            if prevSet.contains(line) { return false }
            let parsed = parseActivityLine(line)
            guard let identity = parsed.identity else { return true }
            for prev in prevParsed {
                guard prev.identity == identity else { continue }
                // Stable recipe id (e.g. Gmail thread): already known → not a new event.
                if parsed.id != nil, prev.id != nil { return false }
                if isPreviewEnrichment(old: prev.preview, new: parsed.preview) { return false }
            }
            return true
        }
    }

    /// True when `new` only fills/extends `old` (not a different message).
    static func isPreviewEnrichment(old: String?, new: String?) -> Bool {
        let o = normalizePreview(old)
        let n = normalizePreview(new)
        if o == n { return true }
        if o.isEmpty { return !n.isEmpty }
        if n.isEmpty { return false }
        return n.hasPrefix(o) || o.hasPrefix(n)
    }

    static func normalizePreview(_ value: String?) -> String {
        guard let value else { return "" }
        let collapsed = value
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed
    }

    static func parseActivityLine(_ line: String) -> ActivityLine {
        var rest = line
        var id: String?
        if let tab = rest.firstIndex(of: "\t") {
            let rawID = String(rest[..<tab]).trimmingCharacters(in: .whitespacesAndNewlines)
            id = rawID.isEmpty ? nil : rawID
            rest = String(rest[rest.index(after: tab)...])
        }
        guard let eq = rest.firstIndex(of: "=") else {
            let sender = rest.trimmingCharacters(in: .whitespacesAndNewlines)
            return ActivityLine(
                id: id,
                sender: sender.isEmpty ? nil : sender,
                preview: nil
            )
        }
        let sender = String(rest[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
        let preview = String(rest[rest.index(after: eq)...])
        return ActivityLine(
            id: id,
            sender: sender.isEmpty ? nil : sender,
            preview: preview.isEmpty ? nil : preview
        )
    }

    static func shouldNotify(
        isMuted: Bool,
        unreadCount: Int,
        addedLines: [String]
    ) -> Bool {
        !isMuted && unreadCount > 0 && !addedLines.isEmpty
    }

    static func shouldNotify(previous: Int, next: Int, isMuted: Bool) -> Bool {
        next > previous && !isMuted
    }

    /// Single decision for the activity-map notify path. Each message is announced once:
    /// - `addedLines` are new to both the baseline and `RecentActivityMemory`.
    /// - `reappearedLineCount` lines were known and came back (scrolled in, list switched);
    ///   they explain any count rise in the same snapshot.
    /// - `countOnlyNotified` is the count a count-only banner already announced; new lines
    ///   are only news while the count is above it.
    /// Otherwise: first seed silent; count↑ → schedule/keep weak; incomplete remount with
    /// pending weak kept when count has not dropped.
    static func activityNotifyDecision(
        isMuted: Bool,
        previousActivity: String?,
        addedLines: [String],
        unreadCount: Int,
        priorNotified: Int,
        previousBadgeCount: Int,
        hasPendingWeak: Bool,
        reappearedLineCount: Int = 0,
        countOnlyNotified: Int? = nil
    ) -> ActivityNotifyDecision {
        if shouldNotify(isMuted: isMuted, unreadCount: unreadCount, addedLines: addedLines) {
            if let countOnlyNotified, unreadCount <= countOnlyNotified { return .silent }
            return .focus
        }

        if reappearedLineCount > 0 { return .silent }

        // Count↑ with no new activity lines (incomplete scrape, same-chat unread↑).
        // Skip first seed (`previousActivity == nil`) — badge-only.
        if previousActivity != nil,
           shouldNotify(previous: priorNotified, next: unreadCount, isMuted: isMuted)
        {
            return hasPendingWeak ? .keepPendingWeak : .scheduleWeak
        }

        // Title/count path may already have advanced `priorNotified` and scheduled a
        // weak banner. An incomplete remount (no added lines) must not cancel that.
        if hasPendingWeak,
           !isMuted,
           previousActivity != nil,
           unreadCount >= previousBadgeCount
        {
            return .keepPendingWeak
        }

        return .silent
    }

    /// A count-only banner covers at most the unread that is still there.
    static func countOnlyNotified(_ current: Int?, afterCount count: Int) -> Int? {
        guard let current, count > 0 else { return nil }
        return min(current, count)
    }

    static func resolveBannerFields(
        sender: String?,
        preview: String?,
        hint: (sender: String?, preview: String?)?
    ) -> (sender: String?, preview: String?) {
        if sender == nil, preview == nil {
            return (nil, nil)
        }
        if let sender {
            let matchedPreview =
                preview
                ?? (hint?.sender == sender ? hint?.preview : nil)
            return (sender, matchedPreview)
        }
        return (nil, preview)
    }

    private static func activityLines(_ raw: String?) -> [String] {
        guard let raw, !raw.isEmpty else { return [] }
        return raw
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Line count helper for baseline completeness checks.
    static func activityLineCount(_ raw: String?) -> Int {
        activityLines(raw).count
    }

    /// Keep every identity; shorten previews so char caps never drop later thread ids
    /// (Gmail Inbox remount after Starred/Sent used to renotify from truncated maps).
    static func compactActivityKey(_ raw: String, previewLimit: Int = 64) -> String {
        activityLines(raw).map { line in
            let parsed = parseActivityLine(line)
            let preview = String((parsed.preview ?? "").prefix(previewLimit))
            if let id = parsed.id {
                return "\(id)\t\(parsed.sender ?? "")=\(preview)"
            }
            if let sender = parsed.sender {
                return "\(sender)=\(preview)"
            }
            return String(line.prefix(120))
        }.joined(separator: "\n")
    }

    /// Incomplete list scrape (e.g. Gmail returning to Inbox): mapped rows &lt; unread
    /// and fewer than the baseline we already trust.
    static func isIncompleteActivityMap(
        previous: String?,
        next: String,
        unreadCount: Int,
        restoredLineCount: Int = 0
    ) -> Bool {
        let nextN = activityLineCount(next)
        guard nextN > 0 else { return true }
        let prevN = max(activityLineCount(previous), restoredLineCount)
        guard prevN > 0 else { return false }
        return unreadCount > nextN && nextN < prevN
    }

    /// Merge `next` into `previous` by identity (next wins on conflict). Keeps
    /// known ids when a partial scrape would otherwise wipe the baseline.
    static func mergeActivityKeys(previous: String?, next: String) -> String {
        var byIdentity: [String: String] = [:]
        for line in activityLines(previous) {
            if let id = parseActivityLine(line).identity {
                byIdentity[id] = line
            }
        }
        for line in activityLines(next) {
            if let id = parseActivityLine(line).identity {
                byIdentity[id] = line
            }
        }
        var out: [String] = []
        var seen = Set<String>()
        for line in activityLines(next) {
            guard let id = parseActivityLine(line).identity else { continue }
            if let merged = byIdentity[id] {
                out.append(merged)
                seen.insert(id)
            }
        }
        for line in activityLines(previous) {
            guard let id = parseActivityLine(line).identity, !seen.contains(id) else { continue }
            out.append(line)
        }
        return out.joined(separator: "\n")
    }
}
