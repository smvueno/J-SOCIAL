import Foundation
import Testing
@testable import JSocial

@Suite("FocusPolicy")
struct FocusPolicyTests {
    @Test
    func slotMatchingActiveAccountAllowsFocus() {
        let id = UUID()
        #expect(FocusPolicy.allowsFocus(slotAccountID: id, activeAccountID: id))
    }

    @Test
    func otherSlotDoesNotAllowFocus() {
        #expect(
            !FocusPolicy.allowsFocus(slotAccountID: UUID(), activeAccountID: UUID())
        )
    }

    @Test
    func nilActiveAccountAllowsNoSlotFocus() {
        #expect(!FocusPolicy.allowsFocus(slotAccountID: UUID(), activeAccountID: nil))
    }

    @Test
    func reassertWhenFirstResponderIsNil() {
        #expect(
            FocusPolicy.shouldReassertFirstResponder(
                windowIsKey: true,
                hasActiveWebView: true,
                activeWebViewIsParked: false,
                firstResponder: .none
            )
        )
    }

    @Test
    func reassertWhenFirstResponderIsWindow() {
        #expect(
            FocusPolicy.shouldReassertFirstResponder(
                windowIsKey: true,
                hasActiveWebView: true,
                activeWebViewIsParked: false,
                firstResponder: .window
            )
        )
    }

    @Test
    func reassertWhenFirstResponderIsAnotherWebView() {
        #expect(
            FocusPolicy.shouldReassertFirstResponder(
                windowIsKey: true,
                hasActiveWebView: true,
                activeWebViewIsParked: false,
                firstResponder: .otherWebView
            )
        )
    }

    @Test
    func skipWhenFirstResponderIsAlreadyActiveWebView() {
        #expect(
            !FocusPolicy.shouldReassertFirstResponder(
                windowIsKey: true,
                hasActiveWebView: true,
                activeWebViewIsParked: false,
                firstResponder: .activeWebView
            )
        )
    }

    @Test
    func skipWhenFirstResponderIsNativeChrome() {
        #expect(
            !FocusPolicy.shouldReassertFirstResponder(
                windowIsKey: true,
                hasActiveWebView: true,
                activeWebViewIsParked: false,
                firstResponder: .other
            )
        )
    }

    @Test
    func skipWhenWindowIsNotKey() {
        #expect(
            !FocusPolicy.shouldReassertFirstResponder(
                windowIsKey: false,
                hasActiveWebView: true,
                activeWebViewIsParked: false,
                firstResponder: .otherWebView
            )
        )
    }

    @Test
    func skipWhenActiveWebViewIsParked() {
        #expect(
            !FocusPolicy.shouldReassertFirstResponder(
                windowIsKey: true,
                hasActiveWebView: true,
                activeWebViewIsParked: true,
                firstResponder: .none
            )
        )
    }

    @Test
    func skipWhenThereIsNoActiveWebView() {
        #expect(
            !FocusPolicy.shouldReassertFirstResponder(
                windowIsKey: true,
                hasActiveWebView: false,
                activeWebViewIsParked: false,
                firstResponder: .window
            )
        )
    }
}
