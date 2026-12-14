import SwiftUI

/// Sample B mode cards shared by Edit Account and Settings defaults.
struct KeepAliveModeCards: View {
    @Binding var policy: AccountKeepAlivePolicy
    @Binding var checkIntervalSeconds: Int
    @Binding var idleCoolSeconds: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(AccountKeepAlivePolicy.allCases, id: \.self) { mode in
                modeCard(mode)
                if policy == mode {
                    fields(for: mode)
                        .padding(.leading, 4)
                        .padding(.bottom, 4)
                }
            }
        }
    }

    @ViewBuilder
    private func modeCard(_ mode: AccountKeepAlivePolicy) -> some View {
        let selected = policy == mode
        Button {
            policy = mode
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .font(.body)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.displayName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(description(for: mode))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func fields(for mode: AccountKeepAlivePolicy) -> some View {
        switch mode {
        case .alwaysWarm:
            EmptyView()
        case .smartWarm:
            VStack(alignment: .leading, spacing: 6) {
                Picker("Keep loaded for", selection: $idleCoolSeconds) {
                    ForEach(AccountKeepAliveLimits.idleCoolPresetsSeconds, id: \.self) { seconds in
                        Text(AccountKeepAliveLimits.idleCoolLabel(for: seconds)).tag(seconds)
                    }
                }
                Text("After you leave, stay loaded this long, then free RAM. Unread while sleeping uses Check every.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                checkEveryPicker
            }
        case .scheduledCheck:
            checkEveryPicker
        }
    }

    @ViewBuilder
    private var checkEveryPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("When sleeping, check every", selection: $checkIntervalSeconds) {
                ForEach(AccountKeepAliveLimits.intervalPresetsSeconds, id: \.self) { seconds in
                    Text(AccountKeepAliveLimits.presetLabel(for: seconds)).tag(seconds)
                }
            }
            Text("How often sleeping accounts wake to refresh unread.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private func description(for mode: AccountKeepAlivePolicy) -> String {
        switch mode {
        case .alwaysWarm:
            "Pinned. Instant alerts when a warm slot is free. Uses more RAM."
        case .smartWarm:
            "Warm while you use it; may sleep after Keep loaded for. Instant alerts only while warm."
        case .scheduledCheck:
            "Unloads when you leave; wakes on Check every to refresh unread."
        }
    }
}
