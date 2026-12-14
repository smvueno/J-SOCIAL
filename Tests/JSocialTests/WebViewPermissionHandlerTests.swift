import Testing
@testable import JSocial

@Suite("WebViewPermissionHandler media capture")
struct WebViewPermissionHandlerTests {
    @Test
    func sameHostAllowed() {
        #expect(WebViewPermissionHandler.isSameSite(requestHost: "meet.google.com", documentHost: "meet.google.com"))
    }

    @Test
    func subdomainEitherDirectionAllowed() {
        #expect(WebViewPermissionHandler.isSameSite(requestHost: "cdn.example.com", documentHost: "example.com"))
        #expect(WebViewPermissionHandler.isSameSite(requestHost: "example.com", documentHost: "app.example.com"))
    }

    @Test
    func lookalikeAndOtherHostsDenied() {
        #expect(!WebViewPermissionHandler.isSameSite(requestHost: "evilexample.com", documentHost: "example.com"))
        #expect(!WebViewPermissionHandler.isSameSite(requestHost: "ads.other.net", documentHost: "example.com"))
    }

    @Test
    func missingHostDenied() {
        #expect(!WebViewPermissionHandler.isSameSite(requestHost: "example.com", documentHost: nil))
        #expect(!WebViewPermissionHandler.isSameSite(requestHost: "", documentHost: "example.com"))
    }
}
