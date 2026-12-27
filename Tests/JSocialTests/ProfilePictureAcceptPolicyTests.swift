import Foundation
import Testing
@testable import JSocial

@Suite("ProfilePictureAcceptPolicy")
struct ProfilePictureAcceptPolicyTests {
    @Test
    func rejectsBelowGlobalFloor() {
        #expect(ProfilePictureAcceptPolicy.sizeRejectionReason(byteCount: 500, recipeMinBytes: nil) == "too-small")
        #expect(ProfilePictureAcceptPolicy.sizeRejectionReason(byteCount: 1199, recipeMinBytes: 8000) == "too-small")
    }

    @Test
    func acceptsAboveGlobalWhenNoRecipeFloor() {
        #expect(ProfilePictureAcceptPolicy.sizeRejectionReason(byteCount: 1200, recipeMinBytes: nil) == nil)
        #expect(ProfilePictureAcceptPolicy.sizeRejectionReason(byteCount: 5000, recipeMinBytes: nil) == nil)
    }

    @Test
    func recipeFloorRejectsGmailMonogramSized() {
        #expect(ProfilePictureAcceptPolicy.sizeRejectionReason(byteCount: 4000, recipeMinBytes: 8000) == "too-small")
        #expect(ProfilePictureAcceptPolicy.sizeRejectionReason(byteCount: 8000, recipeMinBytes: 8000) == nil)
    }

    @Test
    func gmailRecipeDeclaresMinBytes() throws {
        let gmail = try TestSupport.bundledRecipe(RecipeID.gmail)
        #expect(gmail.minProfilePictureBytes == 8000)
        let ig = try TestSupport.bundledRecipe(RecipeID.instagram)
        #expect(ig.minProfilePictureBytes == nil)
    }

    @Test
    func dockRevealOnlyWhenUserChoseProfile() {
        #expect(ProfilePictureAcceptPolicy.shouldRevealOnDock(iconSource: .profilePicture))
        #expect(!ProfilePictureAcceptPolicy.shouldRevealOnDock(iconSource: .serviceIcon))
        #expect(!ProfilePictureAcceptPolicy.shouldRevealOnDock(iconSource: .sfSymbol))
        #expect(!ProfilePictureAcceptPolicy.shouldRevealOnDock(iconSource: .customImage))
        #expect(!ProfilePictureAcceptPolicy.shouldRevealOnDock(iconSource: .monogram))
    }

    @Test
    func rejectionReasonNamesCategory() {
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0])
        #expect(ProfilePictureAcceptPolicy.rejectionReason(for: jpeg) == nil)
        #expect(ProfilePictureAcceptPolicy.rejectionReason(for: Data("<svg/>".utf8)) == "not-image")
        let huge = jpeg + Data(count: ProfilePictureAcceptPolicy.maxBytes)
        #expect(ProfilePictureAcceptPolicy.rejectionReason(for: huge) == "too-large")
    }

    @Test
    func sizeCap() {
        #expect(ProfilePictureAcceptPolicy.isWithinSizeCap(byteCount: ProfilePictureAcceptPolicy.maxBytes))
        #expect(!ProfilePictureAcceptPolicy.isWithinSizeCap(byteCount: ProfilePictureAcceptPolicy.maxBytes + 1))
    }

    @Test
    func imageTypeSniffing() {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0])
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0])
        let gif = Data("GIF89a".utf8) + Data(count: 6)
        let webp = Data("RIFF".utf8) + Data(count: 4) + Data("WEBP".utf8)
        for ok in [png, jpeg, gif, webp] {
            #expect(ProfilePictureAcceptPolicy.isAllowedImage(ok))
        }
        #expect(!ProfilePictureAcceptPolicy.isAllowedImage(Data()))
        #expect(!ProfilePictureAcceptPolicy.isAllowedImage(Data("<svg xmlns=\"\"></svg>".utf8)))
        #expect(!ProfilePictureAcceptPolicy.isAllowedImage(Data("<html>hello world</html>".utf8)))
        #expect(!ProfilePictureAcceptPolicy.isAllowedImage(Data("RIFF".utf8) + Data(count: 4) + Data("WAVE".utf8)))
        let oversized = png + Data(count: ProfilePictureAcceptPolicy.maxBytes)
        #expect(!ProfilePictureAcceptPolicy.isAllowedImage(oversized))
    }

    @Test
    func allowsPublicHttpsURLs() {
        let allowed = [
            "https://example.com/avatar.jpg",
            "https://cdn.whatsapp.net/v/t61.29466-24/x.jpg",
            "https://mmg.whatsapp.net/v/t62.7118-24/x.jpg",
            "https://scontent.cdninstagram.com/v/t51.2885-19/x.jpg",
            "https://scontent.xx.fbcdn.net/v/t1.0-1/x.jpg",
            "https://lh3.googleusercontent.com/a/default-user",
            "https://8.8.8.8/x",
            "https://172.32.0.1/x",
            "https://[2001:4860:4860::8888]/x",
        ]
        for raw in allowed {
            let url = URL(string: raw)!
            #expect(ProfilePictureAcceptPolicy.isAllowedFetchURL(url), "expected allow: \(raw)")
        }
    }

    @Test
    func refusesSchemesUserinfoAndInternalHosts() {
        let denied = [
            "http://example.com/avatar.jpg",
            "file:///etc/passwd",
            "ftp://example.com/x",
            "https://user@example.com/x",
            "https://user:pw@example.com/x",
            "https://localhost/x",
            "https://LOCALHOST/x",
            "https://localhost./x",
            "https://foo.localhost/x",
            "https://printer.local/x",
            "https://127.0.0.1/x",
            "https://127.255.0.3/x",
            "https://0.0.0.0/x",
            "https://10.0.0.5/x",
            "https://172.16.0.1/x",
            "https://172.31.255.1/x",
            "https://192.168.1.1/x",
            "https://169.254.169.254/latest/meta-data/",
            "https://100.64.0.1/x",
            "https://2130706433/x",
            "https://0x7f.1/x",
            "https://[::1]/x",
            "https://[::]/x",
            "https://[0:0:0:0:0:0:0:1]/x",
            "https://[fe80::1]/x",
            "https://[febf::1]/x",
            "https://[fc00::1]/x",
            "https://[fd12:3456::1]/x",
            "https://[::ffff:127.0.0.1]/x",
            "https://[::ffff:7f00:1]/x",
            "https://[::ffff:10.0.0.1]/x",
            "https://[ff02::1]/x",
        ]
        for raw in denied {
            guard let url = URL(string: raw) else { continue }
            #expect(!ProfilePictureAcceptPolicy.isAllowedFetchURL(url), "expected deny: \(raw)")
        }
    }

    @Test
    func redirectTargetsUseTheSameGuard() {
        #expect(ProfilePictureAcceptPolicy.isAllowedFetchURL(URL(string: "https://cdn.example.com/a.jpg")!))
        #expect(!ProfilePictureAcceptPolicy.isAllowedFetchURL(URL(string: "https://192.168.0.1/a.jpg")!))
        #expect(!ProfilePictureAcceptPolicy.isAllowedFetchURL(URL(string: "http://cdn.example.com/a.jpg")!))
        #expect(!ProfilePictureAcceptPolicy.isAllowedFetchURL(URL(string: "https://[::1]/a.jpg")!))
    }

    @Test
    func hostCheckAcceptsBracketedAndRejectsEmpty() {
        #expect(ProfilePictureAcceptPolicy.isAllowedHost("[2001:db8::1]"))
        #expect(!ProfilePictureAcceptPolicy.isAllowedHost("[::1]"))
        #expect(!ProfilePictureAcceptPolicy.isAllowedHost(""))
    }
}
