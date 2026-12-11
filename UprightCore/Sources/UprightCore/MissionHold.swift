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
    /// Days with no alarm scheduled do not break the streak, and neither does a morning
    /// that was skipped on purpose (`skippedDayKeys`). A scheduled morning that went by
    /// without a finished mission does.
    /// `scheduledWeekdays` uses Calendar numbers, 1 = Sunday. Empty means
    /// every day counts, which is the rule for one-off alarms.
    public static func next(
        current: Int,
        lastSuccess: Date?,
        now: Date,
        scheduledWeekdays: Set<Int>,
        calendar: Calendar,
        skippedDayKeys: Set<String> = [],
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
            let skipped = skippedDayKeys.contains(DayKey.make(day, calendar: calendar))
            if !skipped && (scheduledWeekdays.isEmpty || scheduledWeekdays.contains(weekday)) { return 1 }
            cursor = day
        }
        return max(current, 0) + 1
    }
}

/// The alarm rang this morning and the mission was not finished.
/// Stopping an alarm from the banner does not run the Stop intent, so the app
/// would open on Home with the chain still pending. This is how it knows to
/// open the mission instead.
public enum MorningDebt {
    /// The most recent time this alarm was due, looking at today and yesterday.
    /// Yesterday matters for an alarm just before midnight.
    public static func lastFire(
        hour: Int,
        minute: Int,
        weekdays: Set<Int>,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        let today = calendar.startOfDay(for: now)
        for offset in [0, -1] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fire <= now else { continue }
            if weekdays.isEmpty || weekdays.contains(calendar.component(.weekday, from: fire)) {
                return fire
            }
        }
        return nil
    }

    /// Owed while a backup from that fire's chain is still waiting. Finishing the
    /// mission cancels them, and an alarm created after its own time never had any.
    public static func isOwed(
        lastFire: Date?,
        pendingBackups: [Date],
        now: Date,
        chain: TimeInterval
    ) -> Bool {
        guard let lastFire, lastFire <= now else { return false }
        let end = lastFire.addingTimeInterval(chain)
        return pendingBackups.contains { $0 > now && $0 <= end }
    }
}
