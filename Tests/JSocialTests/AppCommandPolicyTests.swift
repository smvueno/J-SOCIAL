import Foundation
import Testing
@testable import JSocial

@Suite("AppCommandPolicy")
struct AppCommandPolicyTests {
    @Test
    func numbersFollowTopBarOrderAndStopAtNine() {
        let ordered = Array("abcdefghijk")
        let numbered = AppCommandPolicy.numbered(ordered)
        #expect(numbered.map(\.number) == Array(1...9))
        #expect(numbered.map(\.item) == Array("abcdefghi"))
    }

    @Test
    func numberPicksThatPosition() {
        let ordered = ["first", "second", "third"]
        #expect(AppCommandPolicy.item(number: 1, in: ordered) == "first")
        #expect(AppCommandPolicy.item(number: 3, in: ordered) == "third")
        #expect(AppCommandPolicy.item(number: 4, in: ordered) == nil)
        #expect(AppCommandPolicy.item(number: 0, in: ordered) == nil)
        #expect(AppCommandPolicy.item(number: 10, in: Array(repeating: "x", count: 12)) == nil)
    }

    @Test
    func onlyTheSideBackButtonGoesBack() {
        #expect(AppCommandPolicy.isMouseBackButton(3))
        #expect(!AppCommandPolicy.isMouseBackButton(2))
        #expect(!AppCommandPolicy.isMouseBackButton(4))
    }

    @Test
    func reloadRetriesAFailedPageAndReopensAClosedOne() {
        #expect(AppCommandPolicy.reloadAction(loadState: .failed(message: "x"), pageIsOpen: true) == .retry)
        #expect(AppCommandPolicy.reloadAction(loadState: .failed(message: "x"), pageIsOpen: false) == .retry)
        #expect(AppCommandPolicy.reloadAction(loadState: .loaded, pageIsOpen: true) == .reload)
        #expect(AppCommandPolicy.reloadAction(loadState: .loading, pageIsOpen: true) == .reload)
        #expect(AppCommandPolicy.reloadAction(loadState: .unloaded, pageIsOpen: false) == .reopen)
    }

    @Test
    func nothingRunsWithoutASelectedAccount() {
        let none = AppCommandAvailability(hasSelection: false, pageCanGoBack: true)
        #expect(!none.canReload && !none.canGoBack && !none.canGoToStartPage)

        let fresh = AppCommandAvailability(hasSelection: true, pageCanGoBack: false)
        #expect(fresh.canReload && fresh.canGoToStartPage && !fresh.canGoBack)

        let browsed = AppCommandAvailability(hasSelection: true, pageCanGoBack: true)
        #expect(browsed.canGoBack)
    }
}
