import Foundation
import WebKit

/// Hosts that stay in-app are the account Start URL host (exact host + its
/// subdomains only) plus recipe `allowedHostSuffixes` — never account-stored
/// user lists or hardcoded service tables.
enum ExternalLinkAllowlist {
    /// Exact host suffix match: `mail.google.com` allows itself and
    /// `foo.mail.google.com`, but not `support.google.com`.
    static func matches(_ candidateHost: String, suffix: String) -> Bool {
        let normalizedHost = candidateHost.lowercased()
        let normalizedSuffix = suffix
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !normalizedSuffix.isEmpty else { return false }
        return normalizedHost == normalizedSuffix
            || normalizedHost.hasSuffix("." + normalizedSuffix)
    }

    /// Start URL host + recipe suffixes. Does **not** read `account.allowedHostSuffixes`.
    static func isAllowedHost(
        _ url: URL,
        startURL: URL,
        recipeSuffixes: [String]
    ) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        var suffixes: [String] = []
        if let startHost = startURL.host {
            suffixes.append(startHost.lowercased())
        }
        for raw in recipeSuffixes {
            let cleaned = raw
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard !cleaned.isEmpty else { continue }
            suffixes.append(cleaned)
        }
        return suffixes.contains { matches(host, suffix: $0) }
    }

    /// Live recipe suffixes for the account’s `recipeID` (not stale account JSON).
    static func recipeSuffixes(
        for account: Account,
        catalog: RecipeCatalog = .shared
    ) -> [String] {
        catalog.recipe(id: account.recipeID).allowedHostSuffixes
    }
}

enum ExternalLinkDecision: Equatable {
    case allowInApp
    case openExternally
    /// Non-http(s) schemes that are not system handlers — never load in-app.
    case cancel
}

enum ExternalLinkPolicy {
    /// mailto/tel/sms always leave the app. With the toggle on, only a real
    /// **link click** (`linkActivated`) to an off-allowlist http(s) host opens the
    /// system browser. Allowlisted hosts always stay in-tab. Redirects, form posts,
    /// SetOSID, auth `window.open` / createWebView (usually `.other`), and subframe
    /// widgets stay in WebKit — never `NSWorkspace.open` for those.
    /// about/data stay in-app; file:// and unknown schemes are cancelled.
    static func decision(
        for url: URL,
        account: Account?,
        isNewWindow: Bool,
        navigationType: NavigationKind,
        targetsSubframe: Bool = false,
        isUserInitiated: Bool = false,
        recipeHostSuffixes: [String]? = nil,
        catalog: RecipeCatalog = .shared
    ) -> ExternalLinkDecision {
        let scheme = url.scheme?.lowercased() ?? ""
        if Self.systemSchemes.contains(scheme) {
            return .openExternally
        }

        // about:blank / data: fixtures stay in-app; file:// and custom schemes do not.
        guard Self.inAppSchemes.contains(scheme) else {
            return .cancel
        }

        // Non-http(s) in-app schemes skip host allowlist checks.
        guard ["http", "https"].contains(scheme) else {
            return .allowInApp
        }

        guard let account, account.openExternalLinks else {
            return .allowInApp
        }

        let suffixes = recipeHostSuffixes
            ?? ExternalLinkAllowlist.recipeSuffixes(for: account, catalog: catalog)
        let allowed = ExternalLinkAllowlist.isAllowedHost(
            url,
            startURL: account.defaultURL,
            recipeSuffixes: suffixes
        )
        // Rule 2/4: allowlisted hosts never leave the tab (including login → inbox).
        guard !allowed else { return .allowInApp }

        return offAllowlistDecision(
            navigationType: navigationType,
            targetsSubframe: targetsSubframe,
            isNewWindow: isNewWindow,
            isUserInitiated: isUserInitiated
        )
    }

    /// Off-allowlist http(s) only: pure gesture rules (unit-tested without hosts).
    /// - `linkActivated` → external (user clicked a link / target=_blank link)
    /// - everything else (form, redirect, SSO popup `.other`) → in-app
    static func offAllowlistDecision(
        navigationType: NavigationKind,
        targetsSubframe: Bool = false,
        isNewWindow: Bool = false,
        isUserInitiated: Bool = false
    ) -> ExternalLinkDecision {
        _ = isNewWindow
        _ = isUserInitiated
        if targetsSubframe {
            return .allowInApp
        }
        // Rule 1: only a real link click leaves the app.
        if navigationType == .linkActivated {
            return .openExternally
        }
        // Rule 3: redirects, form posts, auth window.open — stay in tab.
        return .allowInApp
    }

    /// Schemes WK may load inside an account WebView.
    private static let inAppSchemes: Set<String> = ["http", "https", "about", "data"]

    static var systemSchemes: Set<String> {
        Set(PreferencesStore.shared.current.systemURLSchemes.map { $0.lowercased() })
    }

    enum NavigationKind: Equatable {
        case linkActivated
        case formSubmitted
        case other
    }

    /// `WKNavigationAction.navigationType` is MainActor-isolated (WebKit SDK).
    @MainActor
    static func navigationKind(for navigationAction: WKNavigationAction) -> NavigationKind {
        switch navigationAction.navigationType {
        case .linkActivated:
            return .linkActivated
        case .formSubmitted, .formResubmitted:
            return .formSubmitted
        default:
            return .other
        }
    }

    /// WebKit gesture signal for SPA taps (Instagram, etc.) that arrive as `.other`.
    @MainActor
    static func isUserInitiated(_ navigationAction: WKNavigationAction) -> Bool {
        switch navigationAction.navigationType {
        case .linkActivated, .formSubmitted, .formResubmitted:
            return true
        default:
            break
        }
        if navigationAction.responds(to: Selector(("_isUserInitiated"))) {
            return (navigationAction.value(forKey: "_isUserInitiated") as? Bool) ?? false
        }
        return false
    }
}

/// Which navigation failures are intentional / non-fatal (do not show the failed overlay).
enum NavigationFailurePolicy {
    /// `NSURLErrorCancelled` (-999) and WebKit “Frame load interrupted” (102).
    static func isBenignInterruption(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            return true
        }
        // WebKitErrorDomain Frame load interrupted — policy cancel / superseded nav / popup rewire.
        if nsError.domain == "WebKitErrorDomain", nsError.code == 102 {
            return true
        }
        return false
    }
}
