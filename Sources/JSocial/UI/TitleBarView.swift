import SwiftUI

enum WindowChromeMetrics {
    /// Traffic lights + top chrome (stats + toolbar).
    static let trafficLightRowHeight: CGFloat = 36
    /// Keeps controls clear of the window traffic lights.
    static let trafficLightLeadingClearance: CGFloat = 78
    static let contentHorizontalPadding: CGFloat = 16
    /// Tall enough for dock highlight + label + ~6pt air under it.
    static let barContentHeightWithTitles: CGFloat = 76
    /// Icons-only dock: icon chrome (46) + item padding (8) + bar bottom pad (4).
    static let barContentHeightIconsOnly: CGFloat = 58

    static func barContentHeight(showDockTitles: Bool) -> CGFloat {
        showDockTitles ? barContentHeightWithTitles : barContentHeightIconsOnly
    }

    static func totalBarHeight(showDockTitles: Bool) -> CGFloat {
        trafficLightRowHeight + barContentHeight(showDockTitles: showDockTitles)
    }
}

struct TitleBarView: View {
    @Bindable var session: AppSession
    @ObservedObject private var preferencesStore = PreferencesStore.shared
    let onAdd: () -> Void
    let onEdit: (Account) -> Void
    let onDelete: (Account) -> Void
    let onBack: () -> Void
    let onReload: () -> Void
    let onReset: () -> Void
    let onToggleMute: () -> Void

    private var showDockTitles: Bool { preferencesStore.current.showDockTitles }
    private var showTitleBarStats: Bool { preferencesStore.current.showTitleBarStats }

    var body: some View {
        VStack(spacing: 0) {
            // Top chrome: centered stats, toolbar on the right (services get the full row below).
            ZStack {
                if showTitleBarStats {
                    WebViewPoolStatusView(session: session)
                        .padding(.horizontal, WindowChromeMetrics.trafficLightLeadingClearance)
                        .allowsHitTesting(false)
                }

                HStack(spacing: 0) {
                    Color.clear
                        .frame(width: WindowChromeMetrics.trafficLightLeadingClearance)
                    Spacer(minLength: 0)
                    TitleBarToolbarActions(
                        availability: session.commandAvailability,
                        canMute: session.selectedAccount != nil,
                        isMuted: session.selectedAccount?.isMuted ?? false,
                        onBack: onBack,
                        onReset: onReset,
                        onReload: onReload,
                        onToggleMute: onToggleMute,
                        onAdd: onAdd
                    )
                }
                .padding(.trailing, WindowChromeMetrics.contentHorizontalPadding)
            }
            .frame(height: WindowChromeMetrics.trafficLightRowHeight)
            .frame(maxWidth: .infinity)

            // One full-width service row.
            TopAccountDock(
                session: session,
                showTitles: showDockTitles,
                onEdit: onEdit,
                onDelete: onDelete
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, WindowChromeMetrics.contentHorizontalPadding)
            .padding(.bottom, showDockTitles ? 6 : 4)
            .frame(height: WindowChromeMetrics.barContentHeight(showDockTitles: showDockTitles))
        }
        .frame(height: WindowChromeMetrics.totalBarHeight(showDockTitles: showDockTitles))
        .frame(maxWidth: .infinity)
        .background(.bar)
        .animation(.easeInOut(duration: 0.18), value: showDockTitles)
        .animation(.easeInOut(duration: 0.18), value: showTitleBarStats)
    }
}

struct TitleBarToolbarActions: View {
    let availability: AppCommandAvailability
    let canMute: Bool
    let isMuted: Bool
    let onBack: () -> Void
    let onReset: () -> Void
    let onReload: () -> Void
    let onToggleMute: () -> Void
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            TitleBarActionButton(
                systemName: "chevron.backward",
                help: "Back",
                isEnabled: availability.canGoBack,
                action: onBack
            )
            TitleBarActionButton(
                systemName: "house",
                help: "Go to start page",
                isEnabled: availability.canGoToStartPage,
                action: onReset
            )
            TitleBarActionButton(
                systemName: "arrow.clockwise",
                help: "Reload page",
                isEnabled: availability.canReload,
                action: onReload
            )
            TitleBarActionButton(
                systemName: isMuted ? "bell.slash" : "bell",
                help: isMuted ? "Unmute notifications" : "Mute notifications",
                isEnabled: canMute,
                isActive: isMuted,
                action: onToggleMute
            )
            TitleBarActionButton(systemName: "plus", help: "Add account", action: onAdd)
        }
    }
}

private struct TitleBarActionButton: View {
    let systemName: String
    let help: String
    var isEnabled: Bool = true
    var isActive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isActive ? BrandColor.orange : Color.primary)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .help(help)
    }
}
