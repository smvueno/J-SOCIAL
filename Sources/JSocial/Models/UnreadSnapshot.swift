import Foundation

/// Result of probing a service page for communication unread.
struct UnreadSnapshot: Equatable, Sendable, Hashable {
    var count: Int
    var sender: String?
    var preview: String?
    /// Unread rows as `Name=subtext` lines (Swift diffs for banners).
    var activityKey: String?
    /// Optional DOM dump for unread-debug.log (any recipe).
    var dump: String?

    init(
        count: Int,
        sender: String? = nil,
        preview: String? = nil,
        activityKey: String? = nil,
        dump: String? = nil
    ) {
        self.count = max(0, count)
        self.sender = Self.trimmed(sender, limit: 160)
        self.preview = Self.trimmed(preview, limit: 200)
        // Keep "" (confident empty) distinct from nil (recipe has no activity map).
        // Compact by identity — never hard-cut mid-map (drops thread ids → false banners).
        if let activityKey {
            let trimmed = activityKey.trimmingCharacters(in: .whitespacesAndNewlines)
            self.activityKey =
                trimmed.isEmpty ? "" : UnreadNotifyPolicy.compactActivityKey(trimmed)
        } else {
            self.activityKey = nil
        }
        self.dump = Self.trimmed(dump, limit: 2000)
    }

    /// Human-readable notification body.
    var notificationBody: String {
        let who = sender ?? "New activity"
        if let preview, !preview.isEmpty {
            return "\(who): \(preview)"
        }
        if count <= 0 {
            return who
        }
        if count == 1 {
            return sender == nil ? "1 new message" : "\(who) — 1 new"
        }
        return sender == nil ? "\(count) new messages" : "\(who) — \(count) new"
    }

    static func parseJSONObject(_ any: Any?) -> UnreadSnapshot? {
        guard let dict = any as? [String: Any] else { return nil }
        let count: Int
        if let n = dict["count"] as? Int {
            count = n
        } else if let n = dict["count"] as? Double {
            count = Int(n)
        } else if let s = dict["count"] as? String, let n = Int(s) {
            count = n
        } else {
            return nil
        }
        let activityKey: String?
        if dict.keys.contains("activityKey") {
            activityKey = dict["activityKey"] as? String ?? ""
        } else {
            activityKey = nil
        }
        return UnreadSnapshot(
            count: count,
            sender: dict["sender"] as? String,
            preview: dict["preview"] as? String,
            activityKey: activityKey,
            dump: dict["dump"] as? String
        )
    }

    /// Parse `JSON.stringify` result from `evaluateJavaScript`.
    static func parseJSONString(_ raw: Any?) -> UnreadSnapshot? {
        if let snap = parseJSONObject(raw) { return snap }
        guard let text = raw as? String,
              let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data)
        else { return nil }
        return parseJSONObject(obj)
    }

    private static func trimmed(_ value: String?, limit: Int) -> String? {
        guard let value else { return nil }
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : String(t.prefix(limit))
    }
}
