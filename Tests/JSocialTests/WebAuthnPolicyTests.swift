import Testing
@testable import JSocial

@Suite("WebAuthnPolicy")
struct WebAuthnPolicyTests {
    @Test
    func hideScriptRemovesPublicKeyCredential() {
        #expect(WebAuthnPolicy.hideAPISource.contains("PublicKeyCredential"))
        #expect(WebAuthnPolicy.hideAPISource.contains("delete window.PublicKeyCredential"))
    }
}
