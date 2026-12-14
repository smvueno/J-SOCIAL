import AppKit
import SwiftUI
import WebKit

/// Hosts the manager-owned `WKWebView` in a container so reset/retry can swap instances
/// without relying on SwiftUI identity (account ID stays the same on reset).
struct WebViewHost: NSViewRepresentable {
    let webView: WKWebView
    /// Reports the visible content pane size so the staging park can match it.
    var onContentSizeChange: ((CGSize) -> Void)?

    func makeNSView(context: Context) -> NSView {
        let container = WebViewContainer(frame: .zero)
        container.onContentSizeChange = onContentSizeChange
        container.host(webView)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let container = nsView as? WebViewContainer else { return }
        container.onContentSizeChange = onContentSizeChange
        if container.hosted !== webView {
            container.host(webView)
        }
    }
}

/// Forces a real bounds change once the view leaves 0×0.
/// WhatsApp Web (and similar SPAs) virtualize the chat list from the first measured height —
/// loading while the WKWebView is still zero-sized leaves an empty list until a filter/resize.
enum WebViewLayoutNudge {
    /// Associated-object key (address identity only). Marked unsafe: ObjC assoc APIs are main-thread UI.
    nonisolated(unsafe) private static var nudgedKey: UInt8 = 0

    static func shouldNudge(previous: CGSize, current: CGSize) -> Bool {
        let wasInvalid = previous.width < 1 || previous.height < 1
        let isValid = current.width >= 1 && current.height >= 1
        return wasInvalid && isValid
    }

    /// Bookkeeping when attaching a web view that may already have been nudged in a prior host.
    /// Cold provisional frames are non-zero but never nudged — those still start as 0×0 attach
    /// so the first real container layout triggers one frame resize.
    static func attachBookkeeping(
        existingBounds: CGSize,
        wasPreviouslyNudged: Bool
    ) -> (lastSize: CGSize, didNudgeForCurrentAttach: Bool) {
        guard wasPreviouslyNudged else {
            return (.zero, false)
        }
        let sized = existingBounds.width >= 1 && existingBounds.height >= 1
        return (sized ? existingBounds : .zero, true)
    }

    static func wasPreviouslyNudged(_ webView: WKWebView) -> Bool {
        objc_getAssociatedObject(webView, &nudgedKey) as? Bool ?? false
    }

    @MainActor
    static func apply(to webView: WKWebView) {
        let size = webView.bounds.size
        guard size.width > 1, size.height > 1 else { return }
        let original = webView.superview?.bounds ?? webView.frame
        var shrunk = original
        shrunk.size.height = max(1, original.height - 1)
        webView.frame = shrunk
        webView.layoutSubtreeIfNeeded()
        objc_setAssociatedObject(webView, &nudgedKey, true, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        DispatchQueue.main.async {
            if let superview = webView.superview {
                webView.frame = superview.bounds
            } else {
                webView.frame = original
            }
            webView.layoutSubtreeIfNeeded()
        }
    }
}

final class WebViewContainer: NSView {
    private(set) weak var hosted: WKWebView?
    private var lastSize: CGSize = .zero
    private var didNudgeForCurrentAttach = false
    var onContentSizeChange: ((CGSize) -> Void)?

    func host(_ webView: WKWebView) {
        subviews.forEach { $0.removeFromSuperview() }
        hosted = webView
        let bookkeeping = WebViewLayoutNudge.attachBookkeeping(
            existingBounds: webView.bounds.size,
            wasPreviouslyNudged: WebViewLayoutNudge.wasPreviouslyNudged(webView)
        )
        lastSize = bookkeeping.lastSize
        didNudgeForCurrentAttach = bookkeeping.didNudgeForCurrentAttach
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = [.width, .height]
        webView.frame = bounds
        addSubview(webView)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let size = bounds.size
        if WebViewStagingPolicy.isUsableContentSize(size) {
            onContentSizeChange?(size)
        }
        guard let webView = hosted else { return }
        webView.frame = bounds
        if WebViewLayoutNudge.shouldNudge(previous: lastSize, current: size),
           !didNudgeForCurrentAttach
        {
            didNudgeForCurrentAttach = true
            lastSize = size
            DispatchQueue.main.async { [weak webView] in
                guard let webView else { return }
                WebViewLayoutNudge.apply(to: webView)
            }
        } else {
            lastSize = size
        }
    }
}
