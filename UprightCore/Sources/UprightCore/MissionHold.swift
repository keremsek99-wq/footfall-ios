import Foundation

/// A mission that was opened and not finished is kept across a force-quit.
/// Without this, closing the app was a way out of the mission.
public enum MissionHold {
    /// After this long an unfinished mission is dropped, so a morning that was
    /// abandoned does not cover the app that evening.
    public static let window: TimeInterval = 3 * 60 * 60

    public static func isLive(startedAt: Date?, now: Date, window: TimeInterval = MissionHold.window) -> Bool {
        guard let startedAt else { return false }
        let age = now.timeIntervalSince(startedAt)
        return age >= 0 && age < window
    }
}

public enum MorningStreak {
    /// Days with no alarm scheduled do not break the streak. A scheduled
    /// morning that went by without a finished mission does.
    /// `scheduledWeekdays` uses Calendar numbers, 1 = Sunday. Empty means
    /// every day counts, which is the rule for one-off alarms.
    public static func next(
        current: Int,
        lastSuccess: Date?,
        now: Date,
        scheduledWeekdays: Set<Int>,
        calendar: Calendar,
        longestGapDays: Int = 8
    ) -> Int {
        guard let lastSuccess else { return 1 }
        let lastDay = calendar.startOfDay(for: lastSuccess)
        let today = calendar.startOfDay(for: now)
        guard lastDay < today else { return max(current, 1) }
        var cursor = lastDay
        var skipped = 0
        while let day = calendar.date(byAdding: .day, value: 1, to: cursor), day < today {
            skipped += 1
            if skipped > longestGapDays { return 1 }
            let weekday = calendar.component(.weekday, from: day)
            if scheduledWeekdays.isEmpty || scheduledWeekdays.contains(weekday) { return 1 }
            cursor = day
        }
        return max(current, 0) + 1
    }
}
