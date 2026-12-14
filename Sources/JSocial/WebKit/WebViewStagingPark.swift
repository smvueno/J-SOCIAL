import AppKit
import WebKit

/// Pure sizing / park policy for off-screen warm settle (unit-testable).
enum WebViewStagingPolicy {
    /// Debounce for content-pane resize → park + parked frames (~120ms).
    static let contentResizeDebounceNanoseconds: UInt64 = 120_000_000
    /// Ignore sub-point noise when comparing content sizes.
    static let sizeEqualityThreshold: CGFloat = 1
    /// Far off-screen origin so the park window never appears on any display.
    static let parkWindowOriginOffset: CGFloat = 16_000

    static func sizesApproximatelyEqual(
        _ a: CGSize,
        _ b: CGSize,
        threshold: CGFloat = sizeEqualityThreshold
    ) -> Bool {
        abs(a.width - b.width) < threshold && abs(a.height - b.height) < threshold
    }

    /// Park keep-warm non-active slots only; skip the visible host and short-lived ephemeral checks.
    static func shouldPark(isActive: Bool, isEphemeral: Bool) -> Bool {
        !isActive && !isEphemeral
    }

    static func estimatedContentSize(
        windowContentSize: CGSize,
        showDockTitles: Bool
    ) -> CGSize {
        let chrome = WindowChromeMetrics.totalBarHeight(showDockTitles: showDockTitles)
        return CGSize(
            width: max(1, windowContentSize.width),
            height: max(1, windowContentSize.height - chrome)
        )
    }

    static func isUsableContentSize(_ size: CGSize) -> Bool {
        size.width >= 1 && size.height >= 1
    }

    /// Frame for the dedicated park window (never inside the main key window).
    static func parkWindowFrame(
        contentSize: CGSize,
        originOffset: CGFloat = parkWindowOriginOffset
    ) -> CGRect {
        let size = isUsableContentSize(contentSize)
            ? contentSize
            : CGSize(width: 1200, height: 800)
        return CGRect(
            x: -originOffset - size.width,
            y: -originOffset - size.height,
            width: size.width,
            height: size.height
        )
    }

    /// AppKit may try to rescue off-screen frames onto a display; park refuses that.
    static func unconstrainedParkFrame(_ proposedFrame: CGRect) -> CGRect {
        proposedFrame
    }

    /// True when the park frame overlaps any screen's frame (should stay false after harden).
    static func parkFrameIntersectsAnyScreen(
        _ frame: CGRect,
        screens: [CGRect]
    ) -> Bool {
        screens.contains { $0.intersects(frame) }
    }

    /// Main / sizing windows only — never the warm-tab park host.
    static func isEligibleSizingWindow(_ window: NSWindow) -> Bool {
        !(window is WebViewParkWindow)
    }
}

/// Non-key host for parked warm `WKWebView`s.
/// First responder is per-window; keeping park out of the main key window prevents
/// settle/nudge on siblings from stealing editing focus from the active tab.
@MainActor
final class WebViewParkWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Refuse AppKit's "rescue onto a display" after sleep/wake or screen topology changes.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        WebViewStagingPolicy.unconstrainedParkFrame(frameRect)
    }
}

/// Off-screen staging host so warm WebViews layout at real content size before soft-freeze.
/// Uses a dedicated non-key window (not `isHidden`, not a main-window subview) so WebKit
/// still lays out while park operations cannot change the main window's firstResponder.
@MainActor
final class WebViewStagingPark {
    private let parkView = NSView(frame: .zero)
    private var parkWindow: WebViewParkWindow?
    /// Main window used only for content-size seeding (never hosts parked views).
    private weak var sizingWindow: NSWindow?
    private(set) var contentSize: CGSize = .zero
    private var rePinObservers: [(center: NotificationCenter, token: NSObjectProtocol)] = []
    private var didLogInitialParkFrame = false
    private var lastLoggedParkFrameSignature: String?

    init() {
        parkView.wantsLayer = true
        parkView.layer?.backgroundColor = .clear
        // Never hide — WebKit often skips reliable layout when `isHidden`.
        parkView.isHidden = false
        installRePinObservers()
    }

    /// Ensures the park window exists. `window` is the main window used for size seeding only.
    func ensureAttached(to window: NSWindow?) {
        if let window, WebViewStagingPolicy.isEligibleSizingWindow(window) {
            sizingWindow = window
        }
        ensureParkWindow()
        repositionParkFrame()
    }

    func updateContentSize(_ size: CGSize) {
        guard WebViewStagingPolicy.isUsableContentSize(size) else { return }
        let sizeChanged = !WebViewStagingPolicy.sizesApproximatelyEqual(contentSize, size)
        if sizeChanged {
            contentSize = size
        }
        repositionParkFrame()
        guard sizeChanged else { return }
        for subview in parkView.subviews {
            subview.frame = parkView.bounds
            subview.layoutSubtreeIfNeeded()
        }
    }

    func park(_ webView: WKWebView) {
        ensureAttached(to: resolveSizingWindow())
        seedSizeFromWindowIfNeeded()
        repositionParkFrame()
        if webView.superview !== parkView {
            webView.removeFromSuperview()
            webView.translatesAutoresizingMaskIntoConstraints = true
            webView.autoresizingMask = [.width, .height]
            parkView.addSubview(webView)
        }
        webView.frame = parkView.bounds
        webView.layoutSubtreeIfNeeded()
    }

    func unpark(_ webView: WKWebView) {
        guard webView.superview === parkView else { return }
        webView.removeFromSuperview()
    }

    func isParked(_ webView: WKWebView) -> Bool {
        webView.superview === parkView
    }

    private func installRePinObservers() {
        guard rePinObservers.isEmpty else { return }
        let handler: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rePinParkFrameAfterTopologyChange()
            }
        }
        // Workspace wake posts on NSWorkspace's center, not the default center.
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        rePinObservers.append((
            workspaceCenter,
            workspaceCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main,
                using: handler
            )
        ))
        let appCenter = NotificationCenter.default
        rePinObservers.append((
            appCenter,
            appCenter.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main,
                using: handler
            )
        ))
    }

    private func rePinParkFrameAfterTopologyChange() {
        guard parkWindow != nil else { return }
        repositionParkFrame()
        logParkFrameIfNeeded(reason: "topology-repin")
    }

    private func ensureParkWindow() {
        if parkWindow == nil {
            let frame = WebViewStagingPolicy.parkWindowFrame(contentSize: contentSize)
            let window = WebViewParkWindow(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            // Belt-and-suspenders: stay ordered-in for WebKit, but never paint pixels.
            window.alphaValue = 0
            window.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
            window.level = .normal
            window.contentView = parkView
            parkWindow = window
        }
        guard let parkWindow else { return }
        // Ordered in (for WebKit layout) but never key/main; keep alpha 0 while parked.
        parkWindow.alphaValue = 0
        if !parkWindow.isVisible {
            parkWindow.orderBack(nil)
        }
        if !didLogInitialParkFrame {
            didLogInitialParkFrame = true
            logParkFrameIfNeeded(reason: "created")
        }
    }

    private func resolveSizingWindow() -> NSWindow? {
        if let sizingWindow, sizingWindow.contentView != nil,
           WebViewStagingPolicy.isEligibleSizingWindow(sizingWindow)
        {
            return sizingWindow
        }
        if let key = NSApp.keyWindow, WebViewStagingPolicy.isEligibleSizingWindow(key) {
            return key
        }
        if let main = NSApp.mainWindow, WebViewStagingPolicy.isEligibleSizingWindow(main) {
            return main
        }
        return NSApp.windows.first(where: {
            $0.isVisible && $0.contentView != nil && WebViewStagingPolicy.isEligibleSizingWindow($0)
        })
    }

    private func seedSizeFromWindowIfNeeded() {
        guard !WebViewStagingPolicy.isUsableContentSize(contentSize) else { return }
        guard let window = resolveSizingWindow(), let contentView = window.contentView else { return }
        let estimated = WebViewStagingPolicy.estimatedContentSize(
            windowContentSize: contentView.bounds.size,
            showDockTitles: PreferencesStore.shared.current.showDockTitles
        )
        guard WebViewStagingPolicy.isUsableContentSize(estimated) else { return }
        contentSize = estimated
    }

    private func repositionParkFrame() {
        ensureParkWindow()
        guard let parkWindow else { return }
        let frame = WebViewStagingPolicy.parkWindowFrame(contentSize: contentSize)
        if !WebViewStagingPolicy.sizesApproximatelyEqual(parkWindow.frame.size, frame.size)
            || abs(parkWindow.frame.origin.x - frame.origin.x) > 1
            || abs(parkWindow.frame.origin.y - frame.origin.y) > 1
        {
            parkWindow.setFrame(frame, display: false)
        }
        parkWindow.alphaValue = 0
        parkView.frame = parkWindow.contentView?.bounds
            ?? CGRect(origin: .zero, size: frame.size)
    }

    private func logParkFrameIfNeeded(reason: String) {
        guard let parkWindow else { return }
        let frame = parkWindow.frame
        let screenFrames = NSScreen.screens.map(\.frame)
        let intersects = WebViewStagingPolicy.parkFrameIntersectsAnyScreen(
            frame,
            screens: screenFrames
        )
        let signature = "origin=\(Int(frame.origin.x)),\(Int(frame.origin.y))"
            + "\tsize=\(Int(frame.width))x\(Int(frame.height))"
            + "\tintersectsScreen=\(intersects)"
            + "\talpha=\(parkWindow.alphaValue)"
        guard signature != lastLoggedParkFrameSignature else { return }
        lastLoggedParkFrameSignature = signature
        AccountWebViewManager.appendSharedDebugLog("park-frame \(reason)\t\(signature)")
    }
}
