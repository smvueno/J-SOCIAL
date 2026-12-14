import CoreGraphics
import Foundation
import Testing
@testable import JSocial

@Suite("WebViewLayoutNudge")
struct WebViewLayoutNudgeTests {
    @Test
    func nudgesWhenLeavingZeroSize() {
        #expect(
            WebViewLayoutNudge.shouldNudge(
                previous: .zero,
                current: CGSize(width: 800, height: 600)
            )
        )
        #expect(
            WebViewLayoutNudge.shouldNudge(
                previous: CGSize(width: 0, height: 600),
                current: CGSize(width: 800, height: 600)
            )
        )
    }

    @Test
    func skipsWhenStillInvalidOrAlreadySized() {
        #expect(
            !WebViewLayoutNudge.shouldNudge(
                previous: .zero,
                current: .zero
            )
        )
        #expect(
            !WebViewLayoutNudge.shouldNudge(
                previous: CGSize(width: 800, height: 600),
                current: CGSize(width: 900, height: 700)
            )
        )
    }

    @Test
    func attachBookkeepingResetsForColdNeverNudgedView() {
        let result = WebViewLayoutNudge.attachBookkeeping(
            existingBounds: CGSize(width: 1200, height: 800),
            wasPreviouslyNudged: false
        )
        #expect(result.lastSize == .zero)
        #expect(result.didNudgeForCurrentAttach == false)
    }

    @Test
    func attachBookkeepingSkipsReNudgeForPreviouslyNudgedWarmView() {
        let sized = CGSize(width: 1000, height: 700)
        let result = WebViewLayoutNudge.attachBookkeeping(
            existingBounds: sized,
            wasPreviouslyNudged: true
        )
        #expect(result.lastSize == sized)
        #expect(result.didNudgeForCurrentAttach == true)
    }

    @Test
    func attachBookkeepingMarksNudgedEvenIfBoundsCollapsed() {
        let result = WebViewLayoutNudge.attachBookkeeping(
            existingBounds: .zero,
            wasPreviouslyNudged: true
        )
        #expect(result.lastSize == .zero)
        #expect(result.didNudgeForCurrentAttach == true)
    }
}

@Suite("ContentRevealPolicy")
struct ContentRevealPolicyTests {
    @Test
    func schedulesRevealForUsableURLWhenNotReady() {
        #expect(
            ContentRevealPolicy.shouldReveal(
                url: URL(string: "https://web.whatsapp.com/"),
                alreadyReady: false
            )
        )
        #expect(
            ContentRevealPolicy.shouldReveal(
                url: URL(string: "https://www.instagram.com/direct/inbox/"),
                alreadyReady: false
            )
        )
    }

    @Test
    func skipsBlankOrAlreadyReady() {
        #expect(
            !ContentRevealPolicy.shouldReveal(
                url: URL(string: "about:blank"),
                alreadyReady: false
            )
        )
        #expect(
            !ContentRevealPolicy.shouldReveal(
                url: nil,
                alreadyReady: false
            )
        )
        #expect(
            !ContentRevealPolicy.shouldReveal(
                url: URL(string: "https://web.whatsapp.com/"),
                alreadyReady: true
            )
        )
    }
}
