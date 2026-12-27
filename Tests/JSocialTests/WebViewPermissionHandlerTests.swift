import Foundation
import Testing
import WebKit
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

@Suite("MediaCapturePolicy")
struct MediaCapturePolicyTests {
    @Test
    func optedInRecipeMainFrameIsGranted() {
        #expect(MediaCapturePolicy.decision(
            recipeAllowsMediaCapture: true, isMainFrame: true,
            requestHost: "web.whatsapp.com", documentHost: "web.whatsapp.com"
        ) == .grant)
    }

    @Test
    func optedInRecipeSameSiteFrameIsGranted() {
        #expect(MediaCapturePolicy.decision(
            recipeAllowsMediaCapture: true, isMainFrame: false,
            requestHost: "media.web.whatsapp.com", documentHost: "web.whatsapp.com"
        ) == .grant)
    }

    @Test
    func optedInRecipeCrossSiteFrameAsks() {
        #expect(MediaCapturePolicy.decision(
            recipeAllowsMediaCapture: true, isMainFrame: false,
            requestHost: "ads.example.net", documentHost: "web.whatsapp.com"
        ) == .prompt)
    }

    @Test
    func recipeWithoutOptInAlwaysAsks() {
        #expect(MediaCapturePolicy.decision(
            recipeAllowsMediaCapture: false, isMainFrame: true,
            requestHost: "example.com", documentHost: "example.com"
        ) == .prompt)
    }

    @Test
    func bundledRecipesOptInOnlyWhereDeclared() {
        let catalog = RecipeCatalog.shared
        #expect(MediaCapturePolicy.recipeAllowsMediaCapture(for: nil, catalog: catalog) == false)
        func account(_ recipeID: String, _ url: String) -> Account {
            Account(recipeID: recipeID, shortLabel: "A", defaultURL: URL(string: url)!)
        }
        #expect(MediaCapturePolicy.recipeAllowsMediaCapture(
            for: account(RecipeID.custom, "https://example.com"), catalog: catalog
        ) == false)
        #expect(MediaCapturePolicy.recipeAllowsMediaCapture(
            for: account(RecipeID.gmail, "https://mail.google.com/mail/"), catalog: catalog
        ) == false)
        #expect(MediaCapturePolicy.recipeAllowsMediaCapture(
            for: account(RecipeID.whatsApp, "https://web.whatsapp.com/"), catalog: catalog
        ))
        #expect(MediaCapturePolicy.recipeAllowsMediaCapture(
            for: account(RecipeID.instagram, "https://www.instagram.com/direct/inbox/"), catalog: catalog
        ))
    }
}
