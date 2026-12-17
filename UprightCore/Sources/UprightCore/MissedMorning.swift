import Foundation

/// A morning Yorgan won: today's ring went through its whole backup chain and no mission was
/// finished after it. Home shows it until the next win.
public enum MissedMorning {
    /// A minute after the last backup, so a ring that is still going is never called a loss.
    public static let grace: TimeInterval = 60

    /// Today's ring of a repeating alarm that was missed, or nil.
    /// - ringsSince: when the alarm's time and days were last set. An alarm set after its own
    ///   ring this morning never rang. Nil means set before this was recorded: it counts.
    /// - lastWin: the last finished mission.
    public static func fire(
        hour: Int,
        minute: Int,
        weekdays: Set<Int>,
        skipDayKey: String?,
        ringsSince: Date?,
        lastWin: Date?,
        now: Date,
        chain: TimeInterval,
        calendar: Calendar
    ) -> Date? {
        guard !weekdays.isEmpty,
              let fire = MorningDebt.lastFire(hour: hour, minute: minute, weekdays: weekdays, now: now, calendar: calendar),
              calendar.isDate(fire, inSameDayAs: now),
              now >= fire.addingTimeInterval(chain + grace) else { return nil }
        if let ringsSince, ringsSince > fire { return nil }
        if skipDayKey == DayKey.make(fire, calendar: calendar) { return nil }
        if let lastWin, lastWin >= fire { return nil }
        return fire
    }
}
