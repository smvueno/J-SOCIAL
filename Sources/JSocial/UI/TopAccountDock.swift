import AppKit
import SwiftUI

struct TopAccountDock: View {
    @Bindable var session: AppSession
    var showTitles: Bool = true
    let onEdit: (Account) -> Void
    let onDelete: (Account) -> Void
    @FocusState private var focusedAccountID: UUID?

    /// Movement past this distance (pt) becomes a reorder drag instead of a click.
    private let dragThreshold: CGFloat = 6

    @State private var draggingID: UUID?
    @State private var dragSourceIndex: Int?
    @State private var dragTranslation: CGSize = .zero
    @State private var proposedFinalIndex: Int?
    @State private var itemFrames: [UUID: CGRect] = [:]
    /// Set when a drag past threshold ends so the Button action does not also select.
    @State private var suppressSelect = false

    var body: some View {
        let ordered = session.accountStore.orderedAccounts()
        let isDragging = draggingID != nil

        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(ordered.enumerated()), id: \.element.id) { index, account in
                        let isDraggedItem = draggingID == account.id
                        AccountDockItem(
                            account: account,
                            unreadCount: session.unread.counts[account.id] ?? account.unreadCount,
                            isSelected: account.id == session.selectedAccountID,
                            lifecycleState: session.webManager.lifecycleState(for: account.id),
                            showTitle: showTitles,
                            onSelect: {
                                if suppressSelect {
                                    suppressSelect = false
                                    return
                                }
                                session.select(account.id)
                            },
                            onEdit: { onEdit(account) },
                            onReset: { session.resetToStartPage(account.id) },
                            onDelete: { onDelete(account) },
                            onTogglePin: {
                                session.setPinned(account.id, pinned: account.keepAlivePolicy != .alwaysWarm)
                            },
                            onToggleMute: {
                                session.setMuted(account.id, muted: !account.isMuted)
                            }
                        )
                        // Keep layout space for the drop gap, but no faded “ghost” at the source.
                        .opacity(isDraggedItem ? 0 : 1)
                        .offset(x: gapShift(for: index, orderedCount: ordered.count))
                        .overlay {
                            if isDraggedItem {
                                AccountDockItem(
                                    account: account,
                                    unreadCount: session.unread.counts[account.id] ?? account.unreadCount,
                                    isSelected: account.id == session.selectedAccountID,
                                    lifecycleState: session.webManager.lifecycleState(for: account.id),
                                    showTitle: showTitles,
                                    onSelect: {},
                                    onEdit: {},
                                    onReset: {},
                                    onDelete: {},
                                    onTogglePin: {},
                                    onToggleMute: {}
                                )
                                .offset(x: dragTranslation.width)
                                .allowsHitTesting(false)
                            }
                        }
                        .zIndex(isDraggedItem ? 1 : 0)
                        .id(account.id)
                        .background {
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: DockItemFrameKey.self,
                                    value: [account.id: geo.frame(in: .named("dockScroll"))]
                                )
                            }
                        }
                        .simultaneousGesture(
                            reorderDragGesture(
                                accountID: account.id,
                                index: index,
                                count: ordered.count,
                                scrollProxy: proxy,
                                ordered: ordered
                            )
                        )
                        .focused($focusedAccountID, equals: account.id)
                    }
                }
                .padding(.vertical, 2)
                .coordinateSpace(name: "dockScroll")
            }
            .scrollDisabled(isDragging)
            .background(HorizontalMouseWheelScrollBridge())
        }
        .onPreferenceChange(DockItemFrameKey.self) { itemFrames = $0 }
        .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.86), value: proposedFinalIndex)
        .focusSection()
        .onKeyPress(.leftArrow) {
            moveSelection(by: -1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            moveSelection(by: 1)
            return .handled
        }
    }

    private func reorderDragGesture(
        accountID: UUID,
        index: Int,
        count: Int,
        scrollProxy: ScrollViewProxy,
        ordered: [Account]
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("dockScroll"))
            .onChanged { value in
                if value.translation == .zero { suppressSelect = false }
                let distance = hypot(value.translation.width, value.translation.height)
                guard distance >= dragThreshold else { return }
                guard count >= 2 else { return }

                if draggingID == nil {
                    draggingID = accountID
                    dragSourceIndex = index
                }
                guard draggingID == accountID else { return }

                dragTranslation = value.translation
                let dest = proposedIndex(
                    source: index,
                    translationX: value.translation.width,
                    count: count
                )
                proposedFinalIndex = dest
                // Keep the proposed drop target visible when the dock overflows.
                if ordered.indices.contains(dest) {
                    scrollProxy.scrollTo(ordered[dest].id)
                }
            }
            .onEnded { value in
                let distance = hypot(value.translation.width, value.translation.height)
                defer { clearDragState() }

                guard distance >= dragThreshold else { return }
                guard count >= 2 else { return }
                guard draggingID == accountID,
                      let from = dragSourceIndex,
                      let dest = proposedFinalIndex,
                      from != dest
                else {
                    suppressSelect = true
                    return
                }

                let toOffset = dest > from ? dest + 1 : dest
                session.reorderAccounts(fromOffsets: IndexSet(integer: from), toOffset: toOffset)
                suppressSelect = true
            }
    }

    /// Destination index in the final ordered list (0…count-1).
    private func proposedIndex(source: Int, translationX: CGFloat, count: Int) -> Int {
        let stride = itemStride(around: source)
        let delta = Int((translationX / stride).rounded())
        return min(max(0, source + delta), count - 1)
    }

    private func itemStride(around index: Int) -> CGFloat {
        let ordered = session.accountStore.orderedAccounts()
        guard ordered.indices.contains(index) else { return 80 }
        let id = ordered[index].id
        if let width = itemFrames[id]?.width, width > 1 {
            return width + 4
        }
        return 80
    }

    /// Slide neighbors aside so the drop gap is obvious while dragging.
    private func gapShift(for index: Int, orderedCount: Int) -> CGFloat {
        guard let draggingID,
              let from = dragSourceIndex,
              let dest = proposedFinalIndex,
              from != dest,
              orderedCount >= 2
        else { return 0 }

        let ordered = session.accountStore.orderedAccounts()
        guard ordered.indices.contains(from) else { return 0 }
        // Do not shift the dragged slot itself — the floating overlay follows the pointer.
        if ordered[from].id == draggingID, index == from { return 0 }

        let stride = itemStride(around: from)
        if from < dest {
            if index > from && index <= dest { return -stride }
        } else if from > dest {
            if index >= dest && index < from { return stride }
        }
        return 0
    }

    private func clearDragState() {
        draggingID = nil
        dragSourceIndex = nil
        dragTranslation = .zero
        proposedFinalIndex = nil
    }

    private func moveSelection(by delta: Int) {
        let ordered = session.accountStore.orderedAccounts()
        guard !ordered.isEmpty else { return }
        let currentIndex = ordered.firstIndex(where: { $0.id == session.selectedAccountID }) ?? 0
        let next = (currentIndex + delta + ordered.count) % ordered.count
        let id = ordered[next].id
        session.select(id)
        focusedAccountID = id
    }
}

private struct DockItemFrameKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

/// macOS mouse wheels are vertical; map them to horizontal when the pointer is over the dock’s scroll view.
private struct HorizontalMouseWheelScrollBridge: NSViewRepresentable {
    func makeNSView(context: Context) -> HorizontalMouseWheelScrollView {
        HorizontalMouseWheelScrollView()
    }

    func updateNSView(_ nsView: HorizontalMouseWheelScrollView, context: Context) {}
}

private final class HorizontalMouseWheelScrollView: NSView {
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.redirectIfNeeded(event) ?? event
            }
        } else if window == nil {
            tearDownMonitor()
        }
    }

    private func tearDownMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    /// Let clicks and drags pass through to SwiftUI.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func redirectIfNeeded(_ event: NSEvent) -> NSEvent? {
        guard let window, event.window == window else { return event }
        guard let scrollView = enclosingOrNearbyHorizontalScrollView() else { return event }

        let mouseInWindow = event.locationInWindow
        let scrollFrameInWindow = scrollView.convert(scrollView.bounds, to: nil)
        guard scrollFrameInWindow.contains(mouseInWindow) else { return event }

        // Trackpads already send horizontal deltas; only remap mostly-vertical wheel input.
        let absX = abs(event.scrollingDeltaX)
        let absY = abs(event.scrollingDeltaY)
        guard absY > absX, absY != 0 else { return event }

        let multiplier: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 8
        let clip = scrollView.contentView
        var origin = clip.bounds.origin
        origin.x -= event.scrollingDeltaY * multiplier
        let constrained = clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin
        clip.scroll(to: constrained)
        scrollView.reflectScrolledClipView(clip)
        return nil
    }

    private func enclosingOrNearbyHorizontalScrollView() -> NSScrollView? {
        if let found = findScrollView(startingAt: self) { return found }
        return findScrollView(startingAt: superview)
    }

    private func findScrollView(startingAt root: NSView?) -> NSScrollView? {
        var current = root
        while let view = current {
            if let scroll = view as? NSScrollView {
                return scroll
            }
            for sub in view.subviews {
                if let scroll = sub as? NSScrollView {
                    return scroll
                }
                if let nested = findScrollViewDepthLimited(in: sub, depth: 4) {
                    return nested
                }
            }
            current = view.superview
        }
        return nil
    }

    private func findScrollViewDepthLimited(in view: NSView, depth: Int) -> NSScrollView? {
        if depth <= 0 { return nil }
        if let scroll = view as? NSScrollView { return scroll }
        for sub in view.subviews {
            if let found = findScrollViewDepthLimited(in: sub, depth: depth - 1) {
                return found
            }
        }
        return nil
    }
}
