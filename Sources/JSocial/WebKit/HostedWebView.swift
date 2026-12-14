import AppKit
import WebKit

/// WKWebView that only accepts first responder when it is the active account tab.
final class HostedWebView: WKWebView {
    var debugLabel = ""
    var isFocusAllowed = false {
        didSet {
            if isFocusAllowed {
                didLogFocusRefused = false
            }
        }
    }

    private var didLogFocusRefused = false

    override var acceptsFirstResponder: Bool { isFocusAllowed }

    override func becomeFirstResponder() -> Bool {
        if isFocusAllowed {
            return super.becomeFirstResponder()
        }
        logFocusRefusedIfNeeded()
        return false
    }

    private func logFocusRefusedIfNeeded() {
        guard !didLogFocusRefused else { return }
        didLogFocusRefused = true
        let message = "focus-refused \(debugLabel)"
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                AccountWebViewManager.appendSharedDebugLog(message)
            }
        } else {
            Task { @MainActor in
                AccountWebViewManager.appendSharedDebugLog(message)
            }
        }
    }
}
