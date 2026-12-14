import Foundation
import Testing
@testable import JSocial

@Suite("DeadWebViewHeuristics")
struct DeadWebViewHeuristicsTests {
    @Test
    func nilAndAboutBlankAreUnusable() {
        #expect(DeadWebViewHeuristics.looksUnusable(url: nil))
        #expect(DeadWebViewHeuristics.looksUnusable(url: URL(string: "about:blank")))
        #expect(DeadWebViewHeuristics.looksUnusable(url: URL(string: "about:blank#")))
        #expect(DeadWebViewHeuristics.looksUnusable(url: URL(string: "about:blank%23")))
    }

    @Test
    func realHttpsIsUsable() {
        #expect(!DeadWebViewHeuristics.looksUnusable(url: URL(string: "https://web.whatsapp.com/")))
        #expect(!DeadWebViewHeuristics.looksUnusable(url: URL(string: "https://www.instagram.com/direct/inbox/")))
    }
}

@Suite("WebContentRecoverPolicy")
struct WebContentRecoverPolicyTests {
    @Test
    func allowsFirstRecoverThenSuppressesInsideWindow() {
        let t0 = Date(timeIntervalSince1970: 1_000)
        #expect(WebContentRecoverPolicy.shouldRecreate(recentRecoverTimes: [], now: t0))
        #expect(
            !WebContentRecoverPolicy.shouldRecreate(
                recentRecoverTimes: [t0],
                now: t0.addingTimeInterval(10)
            )
        )
    }

    @Test
    func allowsAgainAfterWindowExpires() {
        let t0 = Date(timeIntervalSince1970: 1_000)
        #expect(
            WebContentRecoverPolicy.shouldRecreate(
                recentRecoverTimes: [t0],
                now: t0.addingTimeInterval(100)
            )
        )
    }
}
