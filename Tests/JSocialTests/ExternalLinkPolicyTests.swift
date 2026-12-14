import Foundation
import Testing
@testable import JSocial

@Suite("ExternalLinkPolicy")
struct ExternalLinkPolicyTests {
    private func account(
        url: String,
        openExternal: Bool,
        recipeID: String = RecipeID.custom,
        /// Stale account JSON must not drive policy (kept for decode compat only).
        staleAccountSuffixes: [String] = []
    ) -> Account {
        Account(
            recipeID: recipeID,
            shortLabel: "Svc",
            defaultURL: URL(string: url)!,
            openExternalLinks: openExternal,
            allowedHostSuffixes: staleAccountSuffixes
        )
    }

    private func decide(
        _ url: String,
        account: Account,
        isNewWindow: Bool = false,
        navigationType: ExternalLinkPolicy.NavigationKind = .linkActivated,
        targetsSubframe: Bool = false,
        isUserInitiated: Bool = false,
        recipeSuffixes: [String] = []
    ) -> ExternalLinkDecision {
        ExternalLinkPolicy.decision(
            for: URL(string: url)!,
            account: account,
            isNewWindow: isNewWindow,
            navigationType: navigationType,
            targetsSubframe: targetsSubframe,
            isUserInitiated: isUserInitiated,
            recipeHostSuffixes: recipeSuffixes
        )
    }

    @Test
    func exactStartHostAllowsSelfAndSubdomainsOnly() {
        let start = URL(string: "https://mail.google.com/mail/")!
        #expect(
            ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://mail.google.com/mail/u/0")!,
                startURL: start,
                recipeSuffixes: []
            )
        )
        #expect(
            ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://foo.mail.google.com/")!,
                startURL: start,
                recipeSuffixes: []
            )
        )
        #expect(
            !ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://support.google.com/")!,
                startURL: start,
                recipeSuffixes: []
            )
        )
        #expect(
            !ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://accounts.google.com/signin")!,
                startURL: start,
                recipeSuffixes: []
            )
        )
    }

    @Test
    func recipeSuffixAllowsListedHostWithoutSiteRootCollapse() {
        let start = URL(string: "https://mail.google.com/mail/")!
        let recipe = ["accounts.google.com"]
        #expect(
            ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://accounts.google.com/signin")!,
                startURL: start,
                recipeSuffixes: recipe
            )
        )
        #expect(
            ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://login.accounts.google.com/")!,
                startURL: start,
                recipeSuffixes: recipe
            )
        )
        #expect(
            !ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://support.google.com/")!,
                startURL: start,
                recipeSuffixes: recipe
            )
        )
    }

    @Test
    func staleAccountAllowedHostSuffixesDoNotDrivePolicy() {
        let acct = account(
            url: "https://mail.google.com/mail/",
            openExternal: true,
            staleAccountSuffixes: ["support.google.com", "google.com"]
        )
        #expect(
            decide(
                "https://support.google.com/help",
                account: acct,
                recipeSuffixes: []
            ) == .openExternally
        )
        #expect(
            decide(
                "https://accounts.google.com/signin",
                account: acct,
                recipeSuffixes: []
            ) == .openExternally
        )
    }

    @Test
    func mailtoAlwaysOpensExternally() {
        #expect(
            decide(
                "mailto:test@example.com",
                account: account(url: "https://mail.google.com/mail/", openExternal: false)
            ) == .openExternally
        )
    }

    @Test
    func dataAndAboutSchemesStayInApp() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        #expect(decide("data:text/html,hi", account: acct, navigationType: .other) == .allowInApp)
        #expect(decide("about:blank", account: acct, navigationType: .other) == .allowInApp)
    }

    @Test
    func fileSchemeIsCancelled() {
        #expect(
            decide(
                "file:///tmp/secret.html",
                account: account(url: "https://mail.google.com/mail/", openExternal: false),
                navigationType: .other
            ) == .cancel
        )
    }

    @Test
    func unknownCustomSchemeIsCancelled() {
        #expect(
            decide(
                "myapp://open?id=1",
                account: account(url: "https://mail.google.com/mail/", openExternal: true)
            ) == .cancel
        )
    }

    @Test
    func httpAndHttpsStayInAppWhenToggleOff() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: false)
        #expect(decide("http://example.com/", account: acct) == .allowInApp)
        #expect(decide("https://example.com/", account: acct) == .allowInApp)
        #expect(decide("https://support.google.com/", account: acct) == .allowInApp)
    }

    @Test
    func offAllowlistHttpOpensExternallyWhenToggleOn() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        #expect(decide("https://news.ycombinator.com/", account: acct) == .openExternally)
        #expect(decide("https://support.google.com/", account: acct) == .openExternally)
    }

    @Test
    func gmailLikeStartHostStaysInAppRecipeAccountsExternalWithoutList() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        #expect(decide("https://mail.google.com/mail/u/0/#inbox", account: acct) == .allowInApp)
        #expect(
            decide(
                "https://accounts.google.com/signin",
                account: acct,
                recipeSuffixes: ["accounts.google.com"]
            ) == .allowInApp
        )
        #expect(
            decide(
                "https://accounts.google.com/signin",
                account: acct,
                recipeSuffixes: []
            ) == .openExternally
        )
    }

    @Test
    func gmailMyAccountSetOSIDStaysInApp() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        let gmailSuffixes = ["accounts.google.com", "myaccount.google.com"]
        #expect(
            decide(
                "https://myaccount.google.com/accounts/SetOSID",
                account: acct,
                recipeSuffixes: gmailSuffixes
            ) == .allowInApp
        )
        // Without allowlist, a *click* would leave — login hops are .other / form, not clicks.
        #expect(
            decide(
                "https://myaccount.google.com/accounts/SetOSID",
                account: acct,
                navigationType: .other,
                recipeSuffixes: ["accounts.google.com"]
            ) == .allowInApp
        )
        #expect(
            decide(
                "https://myaccount.google.com/accounts/SetOSID",
                account: acct,
                navigationType: .formSubmitted,
                recipeSuffixes: ["accounts.google.com"]
            ) == .allowInApp
        )
    }

    @Test
    func clickVersusLoginOffAllowlistRules() {
        // Rule helper: only linkActivated leaves; forms / redirects / popups stay.
        #expect(
            ExternalLinkPolicy.offAllowlistDecision(navigationType: .linkActivated)
                == .openExternally
        )
        #expect(
            ExternalLinkPolicy.offAllowlistDecision(navigationType: .formSubmitted)
                == .allowInApp
        )
        #expect(
            ExternalLinkPolicy.offAllowlistDecision(navigationType: .other)
                == .allowInApp
        )
        #expect(
            ExternalLinkPolicy.offAllowlistDecision(
                navigationType: .other,
                isNewWindow: true,
                isUserInitiated: true
            ) == .allowInApp
        )
        #expect(
            ExternalLinkPolicy.offAllowlistDecision(
                navigationType: .linkActivated,
                targetsSubframe: true
            ) == .allowInApp
        )
        // target=_blank link click still counts as linkActivated → external.
        #expect(
            ExternalLinkPolicy.offAllowlistDecision(
                navigationType: .linkActivated,
                isNewWindow: true
            ) == .openExternally
        )
    }

    @Test
    func offAllowlistUserClicksOpenExternallyAutomaticLoadsStayInApp() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        let off = "https://example.com/doc"
        #expect(decide(off, account: acct, navigationType: .linkActivated) == .openExternally)
        // Form posts / redirects / SSO stay in-app (login safety).
        #expect(decide(off, account: acct, navigationType: .formSubmitted) == .allowInApp)
        #expect(decide(off, account: acct, navigationType: .other) == .allowInApp)
        #expect(decide(off, account: acct, isNewWindow: true, navigationType: .other) == .allowInApp)
        #expect(
            decide(
                "https://www.google.com/",
                account: acct,
                navigationType: .linkActivated
            ) == .openExternally
        )
        #expect(
            decide(
                "https://www.google.com/AccountChooser",
                account: acct,
                navigationType: .other
            ) == .allowInApp
        )
        // SPA `.other` + gesture must NOT leave — that path broke Gmail SSO popups.
        #expect(
            decide(
                "https://l.instagram.com/?u=https%3A%2F%2Fexample.com",
                account: account(url: "https://www.instagram.com/direct/inbox/", openExternal: true),
                navigationType: .other,
                isUserInitiated: true
            ) == .allowInApp
        )
    }

    @Test
    func allowlistedInboxNeverOpensExternallyOnLoginHops() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        let inbox = "https://mail.google.com/mail/u/0/#inbox"
        #expect(decide(inbox, account: acct, navigationType: .linkActivated) == .allowInApp)
        #expect(decide(inbox, account: acct, navigationType: .other) == .allowInApp)
        #expect(
            decide(
                inbox,
                account: acct,
                isNewWindow: true,
                navigationType: .other,
                isUserInitiated: true
            ) == .allowInApp
        )
        #expect(
            decide(
                inbox,
                account: acct,
                isNewWindow: true,
                navigationType: .linkActivated
            ) == .allowInApp
        )
    }

    @Test
    func gmailWidgetHostsStayInAppWhenLoadedInSubframes() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        let widgets = [
            "https://ogs.google.com/u/0/widget/app?origin=https%3A%2F%2Fmail.google.com",
            "https://contacts.google.com/widget/hovercard/v/2?origin=https%3A%2F%2Fmail.google.com",
            "https://studio.workspace.google.com/u/0/sidepanel/workflows?origin=https%3A%2F%2Fmail.google.com",
            "https://www.facebook.com/instagram/login_sync/",
        ]
        for url in widgets {
            #expect(
                decide(url, account: acct, navigationType: .other, targetsSubframe: true)
                    == .allowInApp
            )
        }
    }

    @Test
    func sameStartHostNewWindowStaysInApp() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        #expect(
            decide(
                "https://mail.google.com/mail/u/0/#inbox",
                account: acct,
                isNewWindow: true,
                navigationType: .other
            ) == .allowInApp
        )
    }

    @Test
    func userGestureNewWindowOffAllowlistStaysInAppForSSO() {
        let acct = account(url: "https://mail.google.com/mail/", openExternal: true)
        // Google login: click → window.open(www.google.com…) reports .other, must stay.
        #expect(
            decide(
                "https://www.google.com/AccountChooser",
                account: acct,
                isNewWindow: true,
                navigationType: .other,
                isUserInitiated: true
            ) == .allowInApp
        )
        #expect(
            decide(
                "https://www.google.com/AccountChooser",
                account: acct,
                isNewWindow: false,
                navigationType: .other,
                isUserInitiated: true
            ) == .allowInApp
        )
    }

    @Test
    func benignNavigationInterruptionsAreIgnored() {
        let cancelled = NSError(
            domain: NSURLErrorDomain,
            code: NSURLErrorCancelled,
            userInfo: [NSLocalizedDescriptionKey: "cancelled"]
        )
        let interrupted = NSError(
            domain: "WebKitErrorDomain",
            code: 102,
            userInfo: [NSLocalizedDescriptionKey: "Frame load interrupted"]
        )
        let realFailure = NSError(
            domain: NSURLErrorDomain,
            code: NSURLErrorTimedOut,
            userInfo: [NSLocalizedDescriptionKey: "timed out"]
        )
        #expect(NavigationFailurePolicy.isBenignInterruption(cancelled))
        #expect(NavigationFailurePolicy.isBenignInterruption(interrupted))
        #expect(!NavigationFailurePolicy.isBenignInterruption(realFailure))
    }

    @Test
    func customStartHostDoesNotCollapseToRegistrableDomain() {
        let start = URL(string: "https://docs.example.com/app")!
        #expect(
            !ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://api.example.com/x")!,
                startURL: start,
                recipeSuffixes: []
            )
        )
        #expect(
            ExternalLinkAllowlist.isAllowedHost(
                URL(string: "https://api.example.com/x")!,
                startURL: start,
                recipeSuffixes: ["api.example.com"]
            )
        )
    }

    @Test
    func legacyAccountsDefaultOpenExternalLinksTrue() throws {
        let json = """
        {
          "id": "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
          "serviceKind": "instagram",
          "displayName": "Legacy",
          "shortLabel": "Leg",
          "groupID": "instagram",
          "profileID": "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB",
          "defaultURL": "https://www.instagram.com/",
          "unreadCount": 0,
          "isMuted": false,
          "sortOrder": 0,
          "createdAt": 1700000000,
          "updatedAt": 1700000000
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decoded = try decoder.decode(Account.self, from: Data(json.utf8))
        #expect(decoded.openExternalLinks == true)
        #expect(decoded.allowedHostSuffixes.isEmpty)
    }

    @Test
    func accountJSONStillDecodesAllowedHostSuffixesForCompat() throws {
        let json = """
        {
          "id": "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
          "serviceKind": "gmail",
          "displayName": "Mail",
          "shortLabel": "Mail",
          "groupID": "gmail",
          "profileID": "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB",
          "defaultURL": "https://mail.google.com/mail/",
          "unreadCount": 0,
          "isMuted": false,
          "sortOrder": 0,
          "createdAt": 1700000000,
          "updatedAt": 1700000000,
          "openExternalLinks": true,
          "allowedHostSuffixes": ["support.google.com"]
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decoded = try decoder.decode(Account.self, from: Data(json.utf8))
        #expect(decoded.allowedHostSuffixes == ["support.google.com"])
        // Stale field must not make support.google.com internal when recipe list is empty.
        #expect(
            decide(
                "https://support.google.com/",
                account: decoded,
                recipeSuffixes: []
            ) == .openExternally
        )
    }
}
