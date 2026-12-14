import WebKit

/// Apple only enables working WebAuthn/passkeys in WKWebView with the restricted
/// `com.apple.developer.web-browser.public-key-credential` entitlement. Without it,
/// Google still sees `PublicKeyCredential` and pushes a Bluetooth hybrid passkey
/// flow that fails (“Something went wrong” / Bluetooth). Hiding the API makes
/// sites feature-detect absence and offer password, phone prompt, or backup codes.
enum WebAuthnPolicy {
    static let hideAPISource = """
    (function () {
      try {
        delete window.PublicKeyCredential;
        delete window.AuthenticatorResponse;
        delete window.AuthenticatorAttestationResponse;
        delete window.AuthenticatorAssertionResponse;
      } catch (e) {}
    })();
    """

    @MainActor
    static func apply(to configuration: WKWebViewConfiguration, hide: Bool = true) {
        guard hide else { return }
        let script = WKUserScript(
            source: hideAPISource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        configuration.userContentController.addUserScript(script)
    }
}
