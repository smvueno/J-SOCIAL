import SwiftUI

/// The three keep-alive modes. The account editor also shows the times for the chosen
/// mode; Settings shows the modes only (each service brings its own times).
struct KeepAliveModeCards: View {
    @Binding var policy: AccountKeepAlivePolicy
    private let times: (checkInterval: Binding<Int>, idleCool: Binding<Int>)?

    init(
        policy: Binding<AccountKeepAlivePolicy>,
        checkIntervalSeconds: Binding<Int>,
        idleCoolSeconds: Binding<Int>
    ) {
        self._policy = policy
        self.times = (checkIntervalSeconds, idleCoolSeconds)
    }

    init(policy: Binding<AccountKeepAlivePolicy>) {
        self._policy = policy
        self.times = nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(AccountKeepAlivePolicy.allCases, id: \.self) { mode in
                modeCard(mode)
                if policy == mode, let times {
                    fields(for: mode, checkInterval: times.checkInterval, idleCool: times.idleCool)
                        .padding(.leading, 4)
                        .padding(.bottom, 4)
                }
            }
        }
    }

    private func modeCard(_ mode: AccountKeepAlivePolicy) -> some View {
        ChoiceCard(
            title: KeepAliveWording.name(mode),
            detail: KeepAliveWording.summary(mode),
            isSelected: policy == mode,
            action: { policy = mode }
        )
    }

    @ViewBuilder
    private func fields(
        for mode: AccountKeepAlivePolicy,
        checkInterval: Binding<Int>,
        idleCool: Binding<Int>
    ) -> some View {
        switch mode {
        case .alwaysWarm:
            EmptyView()
        case .smartWarm:
            VStack(alignment: .leading, spacing: 6) {
                Picker("Keep loaded for", selection: idleCool) {
                    ForEach(AccountKeepAliveLimits.idleCoolPresetsSeconds, id: \.self) { seconds in
                        Text(AccountKeepAliveLimits.idleCoolLabel(for: seconds)).tag(seconds)
                    }
                }
                Text("After you leave, it stays loaded this long, then sleeps to free memory.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                checkEveryPicker(checkInterval)
            }
        case .scheduledCheck:
            checkEveryPicker(checkInterval)
        }
    }

    private func checkEveryPicker(_ checkInterval: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("When sleeping, check every", selection: checkInterval) {
                ForEach(AccountKeepAliveLimits.intervalPresetsSeconds, id: \.self) { seconds in
                    Text(AccountKeepAliveLimits.presetLabel(for: seconds)).tag(seconds)
                }
            }
            Text("How often it wakes while asleep to check for new messages.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}
