import Foundation

/// Snooze, limited, not banned (product spec, Faz 1). An alarm allows 0, 1 or 2 snoozes.
/// A snooze lasts until the next ring of the backup chain, about 3 minutes. Nothing is
/// scheduled for it. The time to floor keeps counting from the first ring.
public enum SnoozeRule {
    public static let maximum = 2
    /// One backup spacing plus a minute, for a ring that is answered late.
    public static let window: TimeInterval = BackupPlanner.spacing + 60

    /// Stored values outside 0...2 (or none, for alarms saved before snooze) read as this.
    public static func clamped(_ value: Int?) -> Int {
        min(max(value ?? 0, 0), maximum)
    }

    /// Ring 0 is the main alarm, ring n is backup n. Only the first `allowed` rings show
    /// Snooze, so one morning has at most `allowed` snoozes without counting them.
    public static func offersSnooze(ring: Int, allowed: Int?) -> Bool {
        ring >= 0 && ring < clamped(allowed)
    }

    /// A snooze silences only when another ring is already set inside the window.
    /// Without one (the backups were not armed) the alarm keeps ringing, so a snooze
    /// can never be the end of the morning.
    public static func maySilence(now: Date, scheduledRings: [Date]) -> Bool {
        let end = now.addingTimeInterval(window)
        return scheduledRings.contains { $0 > now && $0 <= end }
    }
}

/// Snoozes per morning, keyed by `DayKey`. Kept on the phone, last `keep` days.
public enum SnoozeLog {
    public static func added(_ log: [String: Int], dayKey: String, keep: Int = 60) -> [String: Int] {
        var log = log
        log[dayKey, default: 0] += 1
        let old = log.keys.sorted().dropLast(max(keep, 1))
        old.forEach { log[$0] = nil }
        return log
    }
}
