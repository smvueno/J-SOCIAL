import SwiftUI

struct EmptyServiceView: View {
    let account: Account

    var body: some View {
        VStack(spacing: 12) {
            Text(account.title())
                .font(.title2.weight(.semibold))
            Text(account.effectiveURL.absoluteString)
                .font(.body)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Text("Page not loaded yet.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
