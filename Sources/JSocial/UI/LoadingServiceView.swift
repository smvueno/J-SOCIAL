import SwiftUI

/// Calm one-row branded cover while a cold (or reloading) WebView is not yet reveal-ready.
struct LoadingServiceView: View {
    let account: Account

    var body: some View {
        HStack(spacing: 10) {
            AccountIconView(account: account, size: 22, isLoaded: true)
            Text(account.title())
                .font(.body)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)
            ProgressView()
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 420)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
