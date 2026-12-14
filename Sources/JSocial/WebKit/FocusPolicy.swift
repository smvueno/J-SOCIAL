import Foundation

enum FocusPolicy {
    enum FirstResponderKind: Equatable, Sendable {
        case none
        case window
        case activeWebView
        case otherWebView
        case other
    }

    static func allowsFocus(slotAccountID: UUID, activeAccountID: UUID?) -> Bool {
        slotAccountID == activeAccountID
    }

    static func shouldReassertFirstResponder(
        windowIsKey: Bool,
        hasActiveWebView: Bool,
        activeWebViewIsParked: Bool,
        firstResponder: FirstResponderKind
    ) -> Bool {
        guard windowIsKey, hasActiveWebView, !activeWebViewIsParked else { return false }
        switch firstResponder {
        case .none, .window, .otherWebView:
            return true
        case .activeWebView, .other:
            return false
        }
    }
}
