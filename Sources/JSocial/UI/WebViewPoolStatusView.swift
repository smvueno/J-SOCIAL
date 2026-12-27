import SwiftUI

struct WebViewPoolStatusView: View {
    @Bindable var session: AppSession
    @StateObject private var resources = ProcessResourceMonitor()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let warm = session.webManager.warmSlotCount
        let max = session.maxWarmSlots
        let alwaysWarm = session.pinnedAccountCount
        let cpu = resources.cpuPercent.map { formatCPU($0) } ?? "—"
        let mem = resources.memoryMegabytes.map { formatMemory($0) } ?? "—"

        Text("\(warm)/\(max) loaded · \(alwaysWarm) always warm · \(cpu) · \(mem)")
            .font(.system(size: 10, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.secondary.opacity(0.55))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .help(
                "Accounts loaded now, out of how many Settings keeps loaded, and how many are always warm. On the icons, a green dot means loaded, a gray dot means asleep, and a flame means always warm. CPU and memory include the web pages J-SOCIAL has open."
            )
            .onAppear { syncResourceSampling() }
            .onChange(of: scenePhase) { _, _ in syncResourceSampling() }
            .onDisappear { resources.stop() }
    }

    private func syncResourceSampling() {
        if scenePhase == .active {
            resources.start()
        } else {
            resources.stop()
        }
    }

    private func formatCPU(_ percent: Double) -> String {
        if percent < 10 {
            return String(format: "%.1f%%", percent)
        }
        return String(format: "%.0f%%", percent)
    }

    private func formatMemory(_ megabytes: Double) -> String {
        if megabytes >= 1024 {
            return String(format: "%.1f GB", megabytes / 1024)
        }
        if megabytes >= 100 {
            return String(format: "%.0f MB", megabytes)
        }
        return String(format: "%.0f MB", megabytes.rounded())
    }
}
