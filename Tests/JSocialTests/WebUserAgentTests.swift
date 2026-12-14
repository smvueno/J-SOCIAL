import Testing
@testable import JSocial

@Suite("WebUserAgent")
struct WebUserAgentTests {
    @Test
    func safariCompatibleIncludesVersionAndSafariTokens() {
        let ua = WebUserAgent.safariCompatible()
        #expect(ua.contains("Version/"))
        #expect(ua.contains("Safari/605.1.15"))
        #expect(ua.contains("Macintosh"))
    }

    @Test
    func chromeCompatibleIncludesChromeToken() {
        let ua = WebUserAgent.chromeCompatible(chromeVersion: "140.0.0.0")
        #expect(ua.contains("Chrome/140.0.0.0"))
        #expect(ua.contains("Safari/537.36"))
    }
}
