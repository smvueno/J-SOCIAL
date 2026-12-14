import AppKit
import SwiftUI

struct AccountDockItem: View {
    let account: Account
    let unreadCount: Int
    let isSelected: Bool
    let lifecycleState: WebViewLifecycleState
    var showTitle: Bool = true
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onReset: () -> Void
    let onDelete: () -> Void
    let onTogglePin: () -> Void
    let onToggleMute: () -> Void

    private let iconSize: CGFloat = 36
    /// Extra room around the glyph so status dots / unread sit inside the selection chrome.
    private let iconPad: CGFloat = 5
    private let statusDotSize: CGFloat = 8
    private var isPinned: Bool { account.keepAlivePolicy == .alwaysWarm }

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: showTitle ? 3 : 0) {
                iconStack
                    .frame(
                        width: iconSize + iconPad * 2,
                        height: iconSize + iconPad * 2
                    )
                    .overlay(alignment: .topTrailing) { unreadBadge }

                if showTitle {
                    Text(account.shortLabel)
                        .font(.system(size: 10))
                        .lineLimit(1)
                        .frame(minWidth: 52, maxWidth: 72)
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .padding(.bottom, showTitle ? 6 : 4)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.1))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(isPinned ? "Unpin" : "Pin for instant alerts") {
                onTogglePin()
            }

            Button(account.isMuted ? "Unmute notifications" : "Mute notifications") {
                onToggleMute()
            }

            Divider()

            Button("Edit Account…") { onEdit() }
            Button("Reset to start page") { onReset() }

            Divider()
            Button("Remove Account…", role: .destructive) { onDelete() }
        }
        .help(helpText)
        .accessibilityLabel(account.title())
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Drag to reorder")
    }

    private var iconStack: some View {
        ZStack {
            AccountIconView(account: account, size: iconSize, isLoaded: lifecycleState != .cold)

            // Dot center sits on the icon’s top-left corner (all icon types).
            lifecycleIndicator
                .offset(x: -iconSize / 2, y: -iconSize / 2)

            if isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.orange)
                    .offset(x: iconSize / 2 - 1, y: iconSize / 2 - 1)
                    .help("Pinned — always stays loaded")
            }
        }
    }

    @ViewBuilder
    private var unreadBadge: some View {
        if let badge = UnreadBadgeFormatting.label(for: unreadCount) {
            Text(badge)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, badge.count > 1 ? 4 : 0)
                .frame(minWidth: 16, minHeight: 16)
                .background(Capsule(style: .continuous).fill(Color(nsColor: .systemRed)))
                .offset(x: -2, y: 2)
        }
    }

    @ViewBuilder
    private var lifecycleIndicator: some View {
        switch lifecycleState {
        case .active:
            EmptyView()
        case .warm:
            Circle()
                .fill(Color.blue.opacity(0.85))
                .frame(width: statusDotSize, height: statusDotSize)
                .help("Warm — switches back instantly")
        case .cold:
            Circle()
                .fill(Color.primary.opacity(0.28))
                .frame(width: statusDotSize, height: statusDotSize)
                .help("Cold — reloads when opened")
        }
    }

    private var lifecycleLabel: String {
        switch lifecycleState {
        case .active: "active"
        case .warm: "warm"
        case .cold: "cold"
        }
    }

    private var helpText: String {
        var parts = [account.title()]
        if unreadCount > 0 { parts.append("\(unreadCount) unread") }
        if isPinned { parts.append("pinned") }
        if account.isMuted { parts.append("muted") }
        parts.append(lifecycleLabel)
        parts.append(account.keepAlivePolicy.shortLabel)
        return parts.joined(separator: " · ")
    }

    private var accessibilityValue: String {
        var parts: [String] = []
        if unreadCount > 0 { parts.append("\(unreadCount) unread") }
        if isPinned { parts.append("pinned") }
        if account.isMuted { parts.append("muted") }
        parts.append(lifecycleLabel)
        parts.append(account.keepAlivePolicy.shortLabel)
        if isSelected { parts.insert("selected", at: 0) }
        return parts.joined(separator: ", ")
    }
}
