import AppKit
import UniformTypeIdentifiers
import WebKit

@MainActor
final class WebViewPermissionHandler: NSObject, WKUIDelegate {
    /// Resolves the account that owns a given web view (set by AccountWebViewManager).
    var accountForWebView: ((WKWebView) -> Account?)?
    /// Retained `about:blank` SSO popups until WebKit closes them (configuration must be kept alive).
    private var retainedPopups: [WKWebView] = []
}

extension WebViewPermissionHandler {
    /// Popups: auth `window.open` (`.other`) stays in-app; `target=_blank` **link** clicks
    /// off-allowlist still open the system browser via `ExternalLinkPolicy`.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        let account = accountForWebView?(webView)
        let kind = ExternalLinkPolicy.navigationKind(for: navigationAction)
        let decision = ExternalLinkPolicy.decision(
            for: url,
            account: account,
            navigationType: kind
        )
        switch decision {
        case .openExternally:
            NSWorkspace.shared.open(url)
            return nil
        case .allowInApp:
            let scheme = url.scheme?.lowercased() ?? ""
            if ["http", "https"].contains(scheme) {
                webView.load(navigationAction.request)
                return nil
            }
            // Google SSO often window.open('about:blank') then sets location — need a real WKWebView.
            if scheme == "about" {
                let popup = WKWebView(frame: .zero, configuration: configuration)
                popup.navigationDelegate = webView.navigationDelegate
                popup.uiDelegate = self
                retainedPopups.append(popup)
                return popup
            }
            return nil
        case .cancel:
            return nil
        }
    }

    func webViewDidClose(_ webView: WKWebView) {
        retainedPopups.removeAll { $0 === webView }
    }

    nonisolated static func isSameSite(requestHost: String, documentHost: String?) -> Bool {
        let a = requestHost.lowercased()
        guard !a.isEmpty, let b = documentHost?.lowercased(), !b.isEmpty else { return false }
        return a == b || a.hasSuffix("." + b) || b.hasSuffix("." + a)
    }

    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void
    ) {
        switch type {
        case .camera, .microphone, .cameraAndMicrophone:
            decisionHandler(MediaCapturePolicy.decision(
                recipeAllowsMediaCapture: MediaCapturePolicy.recipeAllowsMediaCapture(
                    for: accountForWebView?(webView)
                ),
                isMainFrame: frame.isMainFrame,
                requestHost: origin.host,
                documentHost: webView.url?.host
            ))
        @unknown default:
            decisionHandler(.prompt)
        }
    }

    func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.image, .movie, .audio, .pdf, .data]
        panel.begin { response in
            Task { @MainActor in
                completionHandler(response == .OK ? panel.urls : nil)
            }
        }
    }
}

/// Camera and microphone are granted without asking only for recipes that declare
/// `allowsMediaCaptureWithoutAsking`, and only to the page itself or its own site. Everything else asks.
enum MediaCapturePolicy {
    static func recipeAllowsMediaCapture(for account: Account?, catalog: RecipeCatalog = .shared) -> Bool {
        guard let account else { return false }
        return catalog.recipe(id: account.recipeID).allowsMediaCaptureWithoutAsking
    }

    static func decision(
        recipeAllowsMediaCapture: Bool,
        isMainFrame: Bool,
        requestHost: String,
        documentHost: String?
    ) -> WKPermissionDecision {
        guard recipeAllowsMediaCapture else { return .prompt }
        let trusted = isMainFrame
            || WebViewPermissionHandler.isSameSite(requestHost: requestHost, documentHost: documentHost)
        return trusted ? .grant : .prompt
    }
}
