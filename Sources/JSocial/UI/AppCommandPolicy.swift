import Foundation

/// What the Reload command does for the page on screen.
enum ReloadAction: Equatable {
    /// The page failed to load: try again from scratch.
    case retry
    case reload
    /// The page was closed: open it again.
    case reopen
}

/// Menu decisions that need no window: which account a number key opens,
/// and which commands can run right now.
enum AppCommandPolicy {
    /// ⌘1 … ⌘9.
    static let numberedAccountLimit = 9

    /// The first nine accounts in top-bar order, numbered from 1.
    static func numbered<Item>(_ ordered: [Item]) -> [(number: Int, item: Item)] {
        ordered.prefix(numberedAccountLimit).enumerated().map { (number: $0.offset + 1, item: $0.element) }
    }

    static func item<Item>(number: Int, in ordered: [Item]) -> Item? {
        guard (1...numberedAccountLimit).contains(number), ordered.indices.contains(number - 1) else {
            return nil
        }
        return ordered[number - 1]
    }

    /// Button 3 is the side "back" button on a standard five-button mouse.
    static func isMouseBackButton(_ buttonNumber: Int) -> Bool {
        buttonNumber == 3
    }

    static func reloadAction(loadState: AccountLoadState, pageIsOpen: Bool) -> ReloadAction {
        if case .failed = loadState { return .retry }
        return pageIsOpen ? .reload : .reopen
    }
}

struct AppCommandAvailability: Equatable {
    var canReload: Bool
    var canGoBack: Bool
    var canGoToStartPage: Bool

    init(hasSelection: Bool, pageCanGoBack: Bool) {
        canReload = hasSelection
        canGoBack = hasSelection && pageCanGoBack
        canGoToStartPage = hasSelection
    }
}
