import Foundation

/// How leaving an open conversation behaves (recipe-driven).
enum LeaveOpenConversationMode: String, Codable, Sendable, Equatable, Hashable {
    /// Fake Page Visibility hidden; keep URL. Used by WhatsApp.
    case visibility
    /// Stay on current URL; recipe `leave.js` away/restore hooks suppress Read.
    /// Used by Instagram (no inbox hop).
    case stay
    /// Navigate to list/inbox; Resume URL keeps the thread.
    case navigateToList
    /// No leave action (park/freeze only).
    case none
}

/// How list/thread navigation is performed for `navigateToList`.
enum LeaveNavigateStyle: String, Codable, Sendable, Equatable, Hashable {
    /// Prefer SPA-friendly `location.assign`; fall back to `WKWebView.load` if needed.
    case soft
    /// Always `WKWebView.load`.
    case load
}

/// Recipe knobs for leave-open-conversation behavior (optional; missing = off).
struct LeaveOpenConversationConfig: Codable, Equatable, Sendable, Hashable {
    /// Leave behavior. When mode is omitted (no-mode init / JSON missing) and
    /// `pathContainsAny` is non-empty → `.navigateToList` (back-compat with older
    /// Instagram JSON that only set paths); otherwise `.none`. Explicit `.none`
    /// with paths stays `.none`.
    var mode: LeaveOpenConversationMode
    /// If the current path contains any of these substrings, treat as an open chat/thread.
    /// Required for `navigateToList`; unused for `visibility` / `stay`.
    var pathContainsAny: [String]
    /// Inbox/list URL to load on leave. `nil` → account `defaultURL` / recipe start.
    var listURL: URL?
    /// Navigation style for `navigateToList` (and R2 restore). Default `.load`.
    var navigateStyle: LeaveNavigateStyle

    /// Explicit mode (including `.none` with paths). Prefer this when mode is intentional.
    init(
        mode: LeaveOpenConversationMode,
        pathContainsAny: [String] = [],
        listURL: URL? = nil,
        navigateStyle: LeaveNavigateStyle = .load
    ) {
        self.mode = mode
        self.pathContainsAny = pathContainsAny
        self.listURL = listURL
        self.navigateStyle = navigateStyle
    }

    /// Mode omitted: non-empty `pathContainsAny` → `.navigateToList`, else `.none`
    /// (same back-compat as JSON decode). Avoids `mode: LeaveOpenConversationMode?`
    /// where `.none` would mean `Optional.none`.
    init(
        pathContainsAny: [String] = [],
        listURL: URL? = nil,
        navigateStyle: LeaveNavigateStyle = .load
    ) {
        self.pathContainsAny = pathContainsAny
        self.listURL = listURL
        self.navigateStyle = navigateStyle
        self.mode = pathContainsAny.isEmpty ? .none : .navigateToList
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pathContainsAny = try c.decodeIfPresent([String].self, forKey: .pathContainsAny) ?? []
        listURL = try c.decodeIfPresent(URL.self, forKey: .listURL)
        navigateStyle = try c.decodeIfPresent(LeaveNavigateStyle.self, forKey: .navigateStyle) ?? .load
        if let mode = try c.decodeIfPresent(LeaveOpenConversationMode.self, forKey: .mode) {
            self.mode = mode
        } else if !pathContainsAny.isEmpty {
            // Back-compat: older IG JSON set paths only → navigateToList.
            mode = .navigateToList
        } else {
            mode = .none
        }
    }

    private enum CodingKeys: String, CodingKey {
        case mode, pathContainsAny, listURL, navigateStyle
    }
}

/// Pure leave / restore rules (recipe-driven; no RecipeID switches).
enum LeaveOpenConversationPolicy {
    /// Effective mode when config is missing → `.none`.
    static func resolvedMode(_ config: LeaveOpenConversationConfig?) -> LeaveOpenConversationMode {
        config?.mode ?? .none
    }

    /// Path looks like an open conversation per recipe substrings.
    static func isOpenConversation(_ url: URL, pathContainsAny: [String]) -> Bool {
        let path = url.path
        return pathContainsAny.contains { needle in
            !needle.isEmpty && path.contains(needle)
        }
    }

    /// List/inbox URL to load when leaving an open conversation; `nil` = stay put.
    /// Only for `navigateToList`.
    static func listURLIfNeeded(
        current: URL?,
        config: LeaveOpenConversationConfig?,
        accountDefault: URL
    ) -> URL? {
        guard let config, config.mode == .navigateToList,
              !config.pathContainsAny.isEmpty, let current
        else { return nil }
        guard isOpenConversation(current, pathContainsAny: config.pathContainsAny) else {
            return nil
        }
        let list = config.listURL ?? accountDefault
        if current.absoluteString == list.absoluteString { return nil }
        return list
    }

    /// Warm select: reopen `lastURL` when it is still an open conversation and the
    /// parked page is elsewhere (typically the list after leave-to-list).
    /// Only for `navigateToList`.
    static func shouldRestore(
        lastURL: URL?,
        currentURL: URL?,
        config: LeaveOpenConversationConfig?
    ) -> Bool {
        guard let config, config.mode == .navigateToList,
              !config.pathContainsAny.isEmpty, let lastURL
        else { return false }
        guard isOpenConversation(lastURL, pathContainsAny: config.pathContainsAny) else {
            return false
        }
        guard let currentURL else { return true }
        return currentURL.absoluteString != lastURL.absoluteString
    }

    /// Do not replace a thread `lastURL` with a non-conversation (list) URL.
    /// Applies whether or not the account is active (guards late leave-to-list commits).
    static func shouldKeepExistingLastURL(
        proposing: URL,
        existingLastURL: URL?,
        config: LeaveOpenConversationConfig?
    ) -> Bool {
        guard let config, config.mode == .navigateToList,
              !config.pathContainsAny.isEmpty,
              let existing = existingLastURL
        else { return false }
        guard isOpenConversation(existing, pathContainsAny: config.pathContainsAny) else {
            return false
        }
        return !isOpenConversation(proposing, pathContainsAny: config.pathContainsAny)
    }

    /// Soft leave succeeded when the page is no longer an open conversation.
    static func softLeaveReachedList(
        current: URL?,
        config: LeaveOpenConversationConfig?
    ) -> Bool {
        guard let config, config.mode == .navigateToList,
              !config.pathContainsAny.isEmpty, let current
        else { return false }
        return !isOpenConversation(current, pathContainsAny: config.pathContainsAny)
    }

    /// Soft restore succeeded when current matches the target thread.
    /// Soft assign often lands with slash / query / `hl` differences — those count as
    /// success so we skip `WKWebView.load` fallback. Prefers path equivalence; when
    /// `pathContainsAny` is set, also accepts both URLs as open conversations for the
    /// same thread identity (path after the matching needle).
    static func softRestoreReachedThread(
        current: URL?,
        target: URL,
        pathContainsAny: [String] = []
    ) -> Bool {
        guard let current else { return false }
        if navigationPathsMatch(current, target) { return true }
        guard !pathContainsAny.isEmpty,
              isOpenConversation(current, pathContainsAny: pathContainsAny),
              isOpenConversation(target, pathContainsAny: pathContainsAny),
              let currentID = openConversationThreadIdentity(
                  current,
                  pathContainsAny: pathContainsAny
              ),
              let targetID = openConversationThreadIdentity(
                  target,
                  pathContainsAny: pathContainsAny
              )
        else { return false }
        return currentID == targetID
    }

    /// Same host + path, ignoring query/fragment and trailing-slash differences.
    static func navigationPathsMatch(_ a: URL, _ b: URL) -> Bool {
        if let ah = a.host, let bh = b.host, ah != bh { return false }
        return normalizedPath(a) == normalizedPath(b)
    }

    /// Path with trailing slashes stripped (root `/` kept).
    static func normalizedPath(_ url: URL) -> String {
        var path = url.path
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        return path
    }

    /// Thread key from the first matching `pathContainsAny` needle + following segment.
    static func openConversationThreadIdentity(
        _ url: URL,
        pathContainsAny: [String]
    ) -> String? {
        let path = normalizedPath(url)
        for needle in pathContainsAny where !needle.isEmpty {
            guard let range = path.range(of: needle) else { continue }
            let after = path[range.upperBound...]
            let segment = after.split(separator: "/").first.map(String.init) ?? ""
            if segment.isEmpty { return String(path[path.startIndex..<range.upperBound]) }
            return needle + segment
        }
        return nil
    }
}
