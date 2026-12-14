import Foundation
import Testing
@testable import JSocial

@Suite("ProcessResourceSampler")
struct ProcessResourceSamplerTests {
    @Test
    func snapshotIncludesSelfResidentMemory() {
        let snapshot = ProcessResourceSampler.snapshotSelfAndRelated()
        #expect(snapshot != nil)
        #expect((snapshot?.residentBytes ?? 0) > 1_000_000)
        #expect((snapshot?.processCount ?? 0) >= 1)
    }

    @Test
    func cpuPercentRequiresElapsedTime() {
        let a = ProcessResourceSampler.Snapshot(
            cpuTimeNanoseconds: 1_000_000,
            residentBytes: 10,
            processCount: 1
        )
        let b = ProcessResourceSampler.Snapshot(
            cpuTimeNanoseconds: 2_000_000,
            residentBytes: 10,
            processCount: 1
        )
        #expect(ProcessResourceSampler.cpuPercent(previous: a, current: b, elapsedSeconds: 0.01) == nil)
        let percent = ProcessResourceSampler.cpuPercent(previous: a, current: b, elapsedSeconds: 1.0)
        #expect(percent != nil)
        #expect(abs((percent ?? 0) - 0.1) < 0.000_1)
    }
}
