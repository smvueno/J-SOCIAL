import CoreGraphics
import Foundation
import Testing
@testable import JSocial

@Suite("WebViewStagingPolicy")
struct WebViewStagingPolicyTests {
    @Test
    func sizesApproximatelyEqualUsesThreshold() {
        #expect(
            WebViewStagingPolicy.sizesApproximatelyEqual(
                CGSize(width: 1000, height: 700),
                CGSize(width: 1000.5, height: 700.4)
            )
        )
        #expect(
            !WebViewStagingPolicy.sizesApproximatelyEqual(
                CGSize(width: 1000, height: 700),
                CGSize(width: 1002, height: 700)
            )
        )
    }

    @Test
    func shouldParkOnlyNonActiveNonEphemeral() {
        #expect(WebViewStagingPolicy.shouldPark(isActive: false, isEphemeral: false))
        #expect(!WebViewStagingPolicy.shouldPark(isActive: true, isEphemeral: false))
        #expect(!WebViewStagingPolicy.shouldPark(isActive: false, isEphemeral: true))
        #expect(!WebViewStagingPolicy.shouldPark(isActive: true, isEphemeral: true))
    }

    @Test
    func estimatedContentSizeSubtractsChrome() {
        let window = CGSize(width: 1200, height: 900)
        let withTitles = WebViewStagingPolicy.estimatedContentSize(
            windowContentSize: window,
            showDockTitles: true
        )
        let iconsOnly = WebViewStagingPolicy.estimatedContentSize(
            windowContentSize: window,
            showDockTitles: false
        )
        #expect(withTitles.width == 1200)
        #expect(
            withTitles.height
                == 900 - WindowChromeMetrics.totalBarHeight(showDockTitles: true)
        )
        #expect(iconsOnly.width == 1200)
        #expect(
            iconsOnly.height
                == 900 - WindowChromeMetrics.totalBarHeight(showDockTitles: false)
        )
        #expect(iconsOnly.height > withTitles.height)
    }

    @Test
    func estimatedContentSizeClampsTinyWindows() {
        let tiny = WebViewStagingPolicy.estimatedContentSize(
            windowContentSize: CGSize(width: 0, height: 10),
            showDockTitles: true
        )
        #expect(tiny.width == 1)
        #expect(tiny.height == 1)
    }

    @Test
    func parkWindowFrameIsOffscreenWithContentSize() {
        let frame = WebViewStagingPolicy.parkWindowFrame(
            contentSize: CGSize(width: 1100, height: 800)
        )
        #expect(frame.width == 1100)
        #expect(frame.height == 800)
        #expect(frame.origin.x < -1000)
        #expect(frame.origin.y < -1000)
    }

    @Test
    func parkWindowFrameFallsBackWhenSizeUnusable() {
        let frame = WebViewStagingPolicy.parkWindowFrame(contentSize: .zero)
        #expect(frame.width == 1200)
        #expect(frame.height == 800)
        #expect(frame.maxX < 0)
        #expect(frame.maxY < 0)
    }

    @Test
    func unconstrainedParkFrameReturnsProposedUnchanged() {
        let proposed = CGRect(x: -20_000, y: -18_000, width: 1100, height: 800)
        #expect(WebViewStagingPolicy.unconstrainedParkFrame(proposed) == proposed)
    }

    @Test
    func parkFrameIntersectsAnyScreenDetectsOverlap() {
        let screens = [
            CGRect(x: 0, y: 0, width: 1920, height: 1080),
            CGRect(x: 1920, y: 0, width: 2560, height: 1440),
        ]
        let park = WebViewStagingPolicy.parkWindowFrame(
            contentSize: CGSize(width: 1100, height: 800)
        )
        #expect(!WebViewStagingPolicy.parkFrameIntersectsAnyScreen(park, screens: screens))
        #expect(
            WebViewStagingPolicy.parkFrameIntersectsAnyScreen(
                CGRect(x: 100, y: 100, width: 400, height: 300),
                screens: screens
            )
        )
        #expect(
            WebViewStagingPolicy.parkFrameIntersectsAnyScreen(
                CGRect(x: 2000, y: 10, width: 100, height: 100),
                screens: screens
            )
        )
    }
}
