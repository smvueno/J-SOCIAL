import Foundation
import Testing
@testable import JSocial

@Suite("PageHistoryPolicy")
struct PageHistoryPolicyTests {
    private let thread = URL(string: "https://example.com/inbox/thread")!
    private let inbox = URL(string: "https://example.com/inbox")!

    @Test
    func keepsOnlyAUserPageWithSomewhereToGoBackTo() {
        #expect(PageHistoryPolicy.keeps(isEphemeral: false, canGoBack: true, url: thread))
        #expect(!PageHistoryPolicy.keeps(isEphemeral: false, canGoBack: false, url: thread))
        #expect(!PageHistoryPolicy.keeps(isEphemeral: true, canGoBack: true, url: thread))
        #expect(!PageHistoryPolicy.keeps(isEphemeral: false, canGoBack: true, url: nil))
    }

    @Test
    func restoresOnlyWhenThePageReopensWhereTheHistoryEnds() {
        #expect(PageHistoryPolicy.restores(savedURL: thread, loadURL: thread, isEphemeral: false))
        #expect(!PageHistoryPolicy.restores(savedURL: thread, loadURL: inbox, isEphemeral: false))
        #expect(!PageHistoryPolicy.restores(savedURL: nil, loadURL: inbox, isEphemeral: false))
        #expect(!PageHistoryPolicy.restores(savedURL: thread, loadURL: thread, isEphemeral: true))
    }
}
