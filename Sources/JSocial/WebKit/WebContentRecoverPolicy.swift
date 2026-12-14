import Foundation

/// Limits rapid WebContent recreate loops after process death.
/// A content-process crash must not immediately reload into the same failure loop.
enum WebContentRecoverPolicy {
    /// Allow at most `maxInWindow` recovers inside `window` seconds (counting prior ones only).
    /// Default 1: one automatic recreate after process death; a second death soon after
    /// is treated as a reload storm.
    static func shouldRecreate(
        recentRecoverTimes: [Date],
        now: Date = .now,
        window: TimeInterval = 90,
        maxInWindow: Int = 1
    ) -> Bool {
        let recent = recentRecoverTimes.filter { now.timeIntervalSince($0) <= window }
        return recent.count < maxInWindow
    }

    static func prunedTimes(
        _ times: [Date],
        now: Date = .now,
        window: TimeInterval = 90
    ) -> [Date] {
        times.filter { now.timeIntervalSince($0) <= window }
    }
}
