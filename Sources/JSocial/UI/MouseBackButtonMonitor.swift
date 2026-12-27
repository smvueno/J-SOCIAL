import AppKit
import SwiftUI

/// Runs `onBack` when the mouse's back button is pressed over the window this view sits in.
struct MouseBackButtonMonitor: NSViewRepresentable {
    let onBack: () -> Void

    func makeNSView(context: Context) -> MouseBackButtonView {
        let view = MouseBackButtonView()
        view.onBack = onBack
        return view
    }

    func updateNSView(_ nsView: MouseBackButtonView, context: Context) {
        nsView.onBack = onBack
    }
}

final class MouseBackButtonView: NSView {
    var onBack: (() -> Void)?
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseDown) { [weak self] event in
                guard let self,
                      event.window === self.window,
                      AppCommandPolicy.isMouseBackButton(event.buttonNumber) else { return event }
                self.onBack?()
                return nil
            }
        } else if window == nil, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
