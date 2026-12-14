import Combine
import Foundation

/// Publishes CPU % and RSS for this app + descendant WebKit helpers.
@MainActor
final class ProcessResourceMonitor: ObservableObject {
    @Published private(set) var cpuPercent: Double?
    @Published private(set) var memoryMegabytes: Double?

    private var task: Task<Void, Never>?
    private var previous: ProcessResourceSampler.Snapshot?
    private var previousDate: Date?

    func start() {
        guard task == nil else { return }
        previous = nil
        previousDate = nil
        task = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(1_500))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        previous = nil
        previousDate = nil
        cpuPercent = nil
        memoryMegabytes = nil
    }

    private func tick() {
        guard let snapshot = ProcessResourceSampler.snapshotSelfAndRelated() else { return }
        memoryMegabytes = Double(snapshot.residentBytes) / 1_048_576.0

        let now = Date()
        if let previous, let previousDate {
            let elapsed = now.timeIntervalSince(previousDate)
            if let percent = ProcessResourceSampler.cpuPercent(
                previous: previous,
                current: snapshot,
                elapsedSeconds: elapsed
            ) {
                cpuPercent = max(0, percent)
            }
        }
        previous = snapshot
        previousDate = now
    }
}
