import AppKit
import SwiftUI

/// Stable main-window frame memory using AppKit’s UserDefaults frame descriptor
/// (`NSWindow Frame <name>`), not custom Application Support JSON.
///
/// SwiftUI `WindowGroup` rewrites `frameAutosaveName` to type-derived strings and
/// often shows the window before our restore runs (visible jump). We:
/// 1. Catch the window as early as possible and keep it invisible until placed.
/// 2. Mirror our saved descriptor into SwiftUI’s `AppWindow` frame keys so its
///    own first paint already matches.
enum WindowFrameAutosave {
    static let name: NSWindow.FrameAutosaveName = "JSocialMainWindow"
    static var defaultsKey: String { "NSWindow Frame \(name)" }
}

@MainActor
final class JSocialAppDelegate: NSObject, NSApplicationDelegate {
    private var windowObservers: [NSObjectProtocol] = []
    private var boundWindowObservers: [NSObjectProtocol] = []
    private var suppressGeneration: UInt = 0
    private var boundWindow: NSWindow?
    private var didRestoreFrameForBoundWindow = false
    private var isScanningForWindow = true
    /// SwiftUI `openWindow` captured while a scene is alive; survives red-X close.
    private var openMainWindow: (() -> Void)?

    /// Register the SwiftUI opener used when Dock reopen finds no main window.
    func setMainWindowOpener(_ opener: @escaping () -> Void) {
        openMainWindow = opener
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Drops View → Show Tab Bar / Show All Tabs (this app is not multi-tab).
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NotificationCenter.default

        // Prefer synchronous main-queue callbacks — `Task` would defer restore
        // until after the first visible frame (flicker).
        let handler: (Notification) -> Void = { [weak self] note in
            guard let window = note.object as? NSWindow else { return }
            MainActor.assumeIsolated {
                self?.consider(window)
            }
        }
        windowObservers.append(center.addObserver(
            forName: NSWindow.didBecomeMainNotification,
            object: nil,
            queue: .main,
            using: handler
        ))
        windowObservers.append(center.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main,
            using: handler
        ))
        // Fires as the window is about to appear — earlier than become-key.
        windowObservers.append(center.addObserver(
            forName: NSWindow.didExposeNotification,
            object: nil,
            queue: .main,
            using: handler
        ))

        for window in NSApp.windows {
            consider(window)
        }

        #if DEBUG
        let wantsSelfTest =
            ProcessInfo.processInfo.environment["JSOCIAL_TEST_WINDOW_FRAME"] == "1"
            || FileManager.default.fileExists(atPath: "/tmp/jsocial-want-frame-test")
        let wantsVerify =
            FileManager.default.fileExists(atPath: "/tmp/jsocial-want-frame-verify")
        let wantsFullscreenProbe =
            FileManager.default.fileExists(atPath: "/tmp/jsocial-want-frame-fullscreen")
        if wantsFullscreenProbe {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                Self.runFullscreenNonRestoreProbe()
            }
        } else if wantsSelfTest {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                Self.runFrameAutosaveSelfTest()
            }
        } else if wantsVerify {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                Self.runFrameAutosaveVerify()
            }
        }
        #endif
    }

    /// Catch the SwiftUI window on the first update ticks, before it stays on screen
    /// at the wrong place.
    func applicationDidUpdate(_ notification: Notification) {
        guard isScanningForWindow else { return }
        for window in NSApp.windows {
            consider(window)
            if boundWindow != nil, didRestoreFrameForBoundWindow {
                isScanningForWindow = false
                return
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let window = boundWindow {
            persistFrame(of: window)
        }
        for observer in windowObservers + boundWindowObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        windowObservers.removeAll()
        boundWindowObservers.removeAll()
    }

    /// Prefer red-X close (window only); keep app running in the Dock.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Dock / Finder reopen when the main window is minimized, ordered out, or
    /// closed (red X) while the app stays alive. AppKit’s `hasVisibleWindows` is
    /// true whenever any ordered window exists — including `WebViewParkWindow` —
    /// so the default reopen path skips deminiaturize **and** skips creating a
    /// new main window after close. Always present the main window ourselves;
    /// never front the park window.
    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        presentMainWindow(from: sender)
        return false
    }

    /// Deminiaturize / order-front an existing main window, or ask SwiftUI to
    /// open a new one when red-X closed it. Does not touch the warm-tab park.
    @discardableResult
    private func presentMainWindow(from app: NSApplication) -> Bool {
        let window = boundWindow ?? app.windows.first(where: Self.looksLikeMainContentWindow)
        switch MainWindowReopenPolicy.action(
            hasMainWindow: window != nil,
            isMiniaturized: window?.isMiniaturized ?? false
        ) {
        case .deminiaturizeAndFront:
            window?.deminiaturize(nil)
            window?.makeKeyAndOrderFront(nil)
            app.activate(ignoringOtherApps: true)
            return true
        case .orderFront:
            window?.makeKeyAndOrderFront(nil)
            app.activate(ignoringOtherApps: true)
            return true
        case .openNew:
            guard let openMainWindow else { return false }
            openMainWindow()
            app.activate(ignoringOtherApps: true)
            return true
        }
    }

    private func consider(_ window: NSWindow) {
        guard Self.looksLikeMainContentWindow(window) else { return }

        let isNew = boundWindow !== window
        if isNew {
            boundWindow = window
            didRestoreFrameForBoundWindow = false
            window.tabbingMode = .disallowed
            installBoundWindowObservers(for: window)
            restoreFrameQuietly(on: window)
            beginTemporaryFullscreenSuppress(on: window)
        }

        reassertAutosaveName(on: window)
    }

    private func reassertAutosaveName(on window: NSWindow) {
        if window.frameAutosaveName != WindowFrameAutosave.name {
            _ = window.setFrameAutosaveName(WindowFrameAutosave.name)
        }
    }

    /// Hide → place → re-place after SwiftUI’s first layout → show.
    private func restoreFrameQuietly(on window: NSWindow) {
        reassertAutosaveName(on: window)

        guard let descriptor = UserDefaults.standard.string(forKey: WindowFrameAutosave.defaultsKey),
              !descriptor.isEmpty
        else {
            didRestoreFrameForBoundWindow = true
            return
        }

        // Invisible until the saved frame is applied (avoids the jump).
        let previousAlpha = window.alphaValue
        window.alphaValue = 0

        applySavedFrame(descriptor, to: window)

        // SwiftUI often applies its own frame on the next layout pass — hold
        // invisible through that, re-apply, then reveal.
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.boundWindow === window else { return }
            self.applySavedFrame(descriptor, to: window)
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.boundWindow === window else { return }
                self.applySavedFrame(descriptor, to: window)
                self.exitFullscreenIfNeeded(on: window)
                window.alphaValue = previousAlpha > 0 ? previousAlpha : 1
                self.didRestoreFrameForBoundWindow = true
                self.isScanningForWindow = false
            }
        }
    }

    private func applySavedFrame(_ descriptor: String, to window: NSWindow) {
        reassertAutosaveName(on: window)
        if !window.setFrameUsingName(WindowFrameAutosave.name) {
            window.setFrame(from: descriptor)
        }
        // `setFrameUsingName` can no-op if SwiftUI stole the autosave name again.
        if window.frameDescriptor != descriptor {
            window.setFrame(from: descriptor)
        }
    }

    private func persistFrame(of window: NSWindow) {
        reassertAutosaveName(on: window)
        window.saveFrame(usingName: WindowFrameAutosave.name)
        let descriptor = window.frameDescriptor
        UserDefaults.standard.set(descriptor, forKey: WindowFrameAutosave.defaultsKey)
        // So SwiftUI’s first paint on next open already uses the same place/size.
        Self.mirrorDescriptorIntoSwiftUIFrameKeys(descriptor)
    }

    /// Copy our frame into any SwiftUI-derived `NSWindow Frame …AppWindow…` keys.
    private static func mirrorDescriptorIntoSwiftUIFrameKeys(_ descriptor: String) {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys {
            guard key.hasPrefix("NSWindow Frame "),
                  key.contains("AppWindow"),
                  !key.contains("Settings"),
                  key != WindowFrameAutosave.defaultsKey
            else { continue }
            defaults.set(descriptor, forKey: key)
        }
    }

    private func installBoundWindowObservers(for window: NSWindow) {
        for observer in boundWindowObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        boundWindowObservers.removeAll()

        let center = NotificationCenter.default
        let saveEvents: [Notification.Name] = [
            NSWindow.didResizeNotification,
            NSWindow.didMoveNotification,
            NSWindow.didEndLiveResizeNotification,
            NSWindow.willCloseNotification,
        ]
        for name in saveEvents {
            boundWindowObservers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self, weak window] _ in
                MainActor.assumeIsolated {
                    guard let self, let window else { return }
                    self.persistFrame(of: window)
                    if name == NSWindow.willCloseNotification {
                        self.boundWindow = nil
                        self.didRestoreFrameForBoundWindow = false
                        self.isScanningForWindow = true
                    }
                }
            })
        }
    }

    /// SwiftUI main window: large content surface, not a settings/panel sheet.
    static func looksLikeMainContentWindow(_ window: NSWindow) -> Bool {
        if window is NSPanel { return false }
        if window is WebViewParkWindow { return false }
        let frame = window.frame
        guard frame.width >= 800, frame.height >= 500 else { return false }
        return window.styleMask.contains(.resizable) || window.styleMask.contains(.titled)
    }

    private func beginTemporaryFullscreenSuppress(on window: NSWindow) {
        suppressGeneration &+= 1
        let generation = suppressGeneration
        exitFullscreenIfNeeded(on: window)

        for delay in [0.0, 0.15, 0.5, 1.0] as [TimeInterval] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak window] in
                guard let self, let window else { return }
                guard self.suppressGeneration == generation else { return }
                self.exitFullscreenIfNeeded(on: window)
            }
        }
    }

    private func exitFullscreenIfNeeded(on window: NSWindow) {
        guard window.styleMask.contains(.fullScreen) else { return }
        window.toggleFullScreen(nil)
    }

    #if DEBUG
    /// Agent/manual probe: move+save under the stable name, write a marker, quit.
    private static func runFrameAutosaveSelfTest() {
        let dump = NSApp.windows.map { w in
            "panel=\(w is NSPanel) mask=\(w.styleMask.rawValue) frame=\(NSStringFromRect(w.frame)) title=\(w.title) autosave=\(w.frameAutosaveName)"
        }.joined(separator: "\n")

        guard let window = NSApp.windows.first(where: looksLikeMainContentWindow) else {
            let report = "FAIL no main window\nwindows=\(NSApp.windows.count)\n\(dump)"
            try? report.write(toFile: "/tmp/jsocial-frame-test.txt", atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
            return
        }

        _ = window.setFrameAutosaveName(WindowFrameAutosave.name)
        let target = NSRect(x: 140, y: 160, width: 1000, height: 700)
        window.setFrame(target, display: true)
        if !window.isZoomed {
            window.zoom(nil)
        }
        window.saveFrame(usingName: WindowFrameAutosave.name)
        let descriptor = window.frameDescriptor
        UserDefaults.standard.set(descriptor, forKey: WindowFrameAutosave.defaultsKey)
        mirrorDescriptorIntoSwiftUIFrameKeys(descriptor)
        UserDefaults.standard.synchronize()

        let name = window.frameAutosaveName
        let defaults = UserDefaults.standard.string(forKey: WindowFrameAutosave.defaultsKey) ?? "missing"
        let report = [
            "OK",
            "frameAutosaveName=\(name)",
            "defaults=\(defaults)",
            "frame=\(NSStringFromRect(window.frame))",
            "zoomed=\(window.isZoomed)",
            "fullscreen=\(window.styleMask.contains(.fullScreen))",
            "bundleId=\(Bundle.main.bundleIdentifier ?? "nil")",
        ].joined(separator: "\n")
        try? report.write(toFile: "/tmp/jsocial-frame-test.txt", atomically: true, encoding: .utf8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSApp.terminate(nil)
        }
    }

    /// Agent probe: capture restored frame/zoom/fullscreen without mutating, then quit.
    private static func runFrameAutosaveVerify() {
        guard let window = NSApp.windows.first(where: looksLikeMainContentWindow) else {
            try? "FAIL no main window".write(toFile: "/tmp/jsocial-frame-verify.txt", atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
            return
        }
        let report = [
            "OK",
            "frame=\(NSStringFromRect(window.frame))",
            "zoomed=\(window.isZoomed)",
            "fullscreen=\(window.styleMask.contains(.fullScreen))",
            "autosave=\(window.frameAutosaveName)",
            "defaults=\(UserDefaults.standard.string(forKey: WindowFrameAutosave.defaultsKey) ?? "missing")",
        ].joined(separator: "\n")
        try? report.write(toFile: "/tmp/jsocial-frame-verify.txt", atomically: true, encoding: .utf8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            NSApp.terminate(nil)
        }
    }

    /// Enter fullscreen, persist, quit — next verify launch should be non-fullscreen.
    private static func runFullscreenNonRestoreProbe() {
        guard let window = NSApp.windows.first(where: looksLikeMainContentWindow) else {
            try? "FAIL no main window".write(toFile: "/tmp/jsocial-frame-fullscreen.txt", atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
            return
        }
        if !window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            window.saveFrame(usingName: WindowFrameAutosave.name)
            let descriptor = window.frameDescriptor
            UserDefaults.standard.set(descriptor, forKey: WindowFrameAutosave.defaultsKey)
            mirrorDescriptorIntoSwiftUIFrameKeys(descriptor)
            UserDefaults.standard.synchronize()
            let report = [
                "OK saved while fullscreen=\(window.styleMask.contains(.fullScreen))",
                "defaults=\(UserDefaults.standard.string(forKey: WindowFrameAutosave.defaultsKey) ?? "missing")",
            ].joined(separator: "\n")
            try? report.write(toFile: "/tmp/jsocial-frame-fullscreen.txt", atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
    }
    #endif
}
