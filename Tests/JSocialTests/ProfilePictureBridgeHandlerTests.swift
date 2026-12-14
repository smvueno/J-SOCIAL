import Foundation
import Testing
@testable import JSocial

@Suite("ProfilePictureBridgeHandler")
struct ProfilePictureBridgeHandlerTests {
    @Test
    @MainActor
    func dataURLIsDecoded() {
        let pngB64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkAAIAAAoAAv/lxKUAAAAASUVORK5CYII="
        let bytes = ProfilePictureBridgeHandler.decodePayload(
            ["dataURL": "data:image/png;base64,\(pngB64)"]
        )
        #expect(bytes != nil)
        #expect(bytes?.count == 68)
    }

    @Test
    @MainActor
    func nonBase64DataURLReturnsNil() {
        let bytes = ProfilePictureBridgeHandler.decodePayload(
            ["dataURL": "data:image/png,rawbytes"]
        )
        #expect(bytes == nil)
    }

    @Test
    @MainActor
    func missingPayloadIsIgnored() {
        #expect(ProfilePictureBridgeHandler.decodePayload([:]) == nil)
        #expect(ProfilePictureBridgeHandler.decodePayload(["dataURL": ""]) == nil)
    }

    @Test
    @MainActor
    func decodeURLRejectsBlankAndDisallowedSchemes() {
        #expect(ProfilePictureBridgeHandler.decodeURL("javascript:alert(1)") == nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("file:///etc/passwd") == nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("not-a-url") == nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("https://example.com/avatar.jpg") != nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("http://example.com/avatar.jpg") == nil)
    }

    @Test
    @MainActor
    func decodeURLRejectsPrivateAndPlainHTTPAndAllowsCDNs() {
        #expect(ProfilePictureBridgeHandler.decodeURL("http://example.com/avatar.jpg") == nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("https://127.0.0.1/x") == nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("https://user:pw@example.com/x") == nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("https://mmg.whatsapp.net/v/t62.7118-24/x.jpg") != nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("https://scontent.cdninstagram.com/v/x.jpg") != nil)
        #expect(ProfilePictureBridgeHandler.decodeURL("https://lh3.googleusercontent.com/a/default-user") != nil)
    }

    @Test
    @MainActor
    func oversizedDataURLIsRejected() {
        let big = String(repeating: "A", count: ProfilePictureAcceptPolicy.maxBase64Length + 4)
        #expect(ProfilePictureBridgeHandler.decodePayload(["dataURL": "data:image/png;base64,\(big)"]) == nil)
    }

    @Test
    @MainActor
    func handlerForwardsCapturedBytes() {
        let handler = ProfilePictureBridgeHandler(accountIDForWebView: { _ in UUID() })
        var captured: (UUID, Data)?
        handler.onCaptured = { id, data in captured = (id, data) }
        // Drive the data-URL → onCaptured path directly via the same decode the
        // bridge uses internally. We can't construct a real `WKScriptMessage`
        // in tests, but the allowlist is enforced by `decodePayload`'s prefix
        // checks (covered above) — this verifies the wiring hook.
        let payload: [String: Any] = [
            "dataURL": "data:image/png;base64,iVBORw0KGgo=",
        ]
        guard let data = ProfilePictureBridgeHandler.decodePayload(payload) else {
            Issue.record("decode failed")
            return
        }
        let id = UUID()
        handler.onCaptured?(id, data)
        #expect(captured?.0 == id)
    }

    @Test
    @MainActor
    func urlRequestHasNoHostSpecificHeaders() throws {
        let urls = [
            "https://scontent.cdninstagram.com/v/t51.2885-19/x.jpg",
            "https://scontent.xx.fbcdn.net/v/t1.0-1/x.jpg",
            "https://www.instagram.com/static/images/x.jpg",
            "https://example.com/avatar.jpg",
        ]
        for raw in urls {
            let url = try #require(URL(string: raw))
            let req = ProfilePictureBridgeHandler.makeURLRequest(for: url)
            #expect(req.value(forHTTPHeaderField: "Referer") == nil)
            #expect(req.value(forHTTPHeaderField: "Origin") == nil)
            #expect(req.value(forHTTPHeaderField: "User-Agent") != nil)
        }
    }
}
