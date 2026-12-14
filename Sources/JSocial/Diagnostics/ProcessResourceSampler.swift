import Darwin
import Foundation

/// Lightweight sampling for this process plus processes we are responsible for
/// (WebKit WebContent / Networking / GPU XPC helpers are parented to launchd,
/// so PPID trees miss them — use `responsibility_get_pid_responsible_for_pid`).
enum ProcessResourceSampler {
    struct Snapshot: Equatable, Sendable {
        /// Cumulative user+system CPU time for the process set.
        var cpuTimeNanoseconds: UInt64
        var residentBytes: UInt64
        /// Main app + attributed helpers (for tests / diagnostics).
        var processCount: Int
    }

    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    /// Declared in libSystem; attributes XPC services to the owning app.
    private static let responsiblePIDForPID: (@convention(c) (pid_t) -> pid_t)? = {
        guard let handle = dlopen(nil, RTLD_LAZY) else { return nil }
        typealias Fn = @convention(c) (pid_t) -> pid_t
        guard let sym = dlsym(handle, "responsibility_get_pid_responsible_for_pid") else {
            return nil
        }
        return unsafeBitCast(sym, to: Fn.self)
    }()

    static func snapshotSelfAndRelated() -> Snapshot? {
        let root = getpid()
        guard let pids = allPIDs() else { return nil }

        var cpuTicks: UInt64 = 0
        var resident: UInt64 = 0
        var count = 0
        var foundRoot = false

        for pid in pids {
            guard isRelated(pid, to: root) else { continue }
            guard let info = taskInfo(pid: pid) else { continue }
            if pid == root { foundRoot = true }
            count += 1
            cpuTicks &+= UInt64(info.pti_total_user) &+ UInt64(info.pti_total_system)
            resident &+= UInt64(max(info.pti_resident_size, 0))
        }

        guard foundRoot else { return nil }
        return Snapshot(
            cpuTimeNanoseconds: nanoseconds(fromMachTime: cpuTicks),
            residentBytes: resident,
            processCount: count
        )
    }

    /// Activity Monitor–style % (may exceed 100 on multi-core work).
    static func cpuPercent(
        previous: Snapshot,
        current: Snapshot,
        elapsedSeconds: TimeInterval
    ) -> Double? {
        guard elapsedSeconds > 0.05 else { return nil }
        guard current.cpuTimeNanoseconds >= previous.cpuTimeNanoseconds else { return nil }
        let delta = current.cpuTimeNanoseconds - previous.cpuTimeNanoseconds
        let elapsedNanos = elapsedSeconds * 1_000_000_000
        guard elapsedNanos > 0 else { return nil }
        return (Double(delta) / elapsedNanos) * 100.0
    }

    // MARK: - Private

    private static func isRelated(_ pid: pid_t, to root: pid_t) -> Bool {
        if pid == root { return true }
        if let responsible = responsiblePIDForPID?(pid), responsible == root {
            return true
        }
        return false
    }

    private static func nanoseconds(fromMachTime ticks: UInt64) -> UInt64 {
        let numer = UInt64(timebase.numer)
        let denom = UInt64(timebase.denom)
        guard numer != 0, denom != 0 else { return ticks }
        if numer == denom { return ticks }
        let scaled = ticks.multipliedReportingOverflow(by: numer)
        if scaled.overflow {
            return UInt64((Double(ticks) * Double(numer) / Double(denom)).rounded())
        }
        return scaled.partialValue / denom
    }

    private static func allPIDs() -> [pid_t]? {
        let bufferSize = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard bufferSize > 0 else { return nil }
        let capacity = Int(bufferSize) / MemoryLayout<pid_t>.stride
        var pids = [pid_t](repeating: 0, count: capacity)
        let written = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, bufferSize)
        guard written > 0 else { return nil }
        let count = Int(written) / MemoryLayout<pid_t>.stride
        return Array(pids.prefix(count).filter { $0 > 0 })
    }

    private static func taskInfo(pid: pid_t) -> proc_taskinfo? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.stride)
        let result = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size)
        guard result == size else { return nil }
        return info
    }
}
