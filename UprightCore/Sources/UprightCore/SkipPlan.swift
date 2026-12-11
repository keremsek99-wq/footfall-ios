import Foundation

/// "Skip next ring": one morning of a repeating alarm stays quiet, and the alarm carries on after it.
///
/// AlarmKit cannot skip one occurrence of a repeating alarm. While a morning is skipped, the
/// repeating main alarm is registered without that weekday, and the same weekday a week later
/// rings from a fixed alarm (`resume`, ring 0 of that morning's chain). That fixed ring is what
/// brings the weekday back even if the app is never opened: a ring opens the mission, and the app
/// then registers the full week again. The weekday's other mornings are not lost in between,
/// because the next one after the skipped morning is the resume ring itself.
public enum SkipPlan {
    /// Inside this window before the ring, skipping asks for the alarm's mission first, so a
    /// half-asleep tap at 5 a.m. is not a way out of the morning. A product choice, not a study.
    public static let proofWindow: TimeInterval = 3 * 60 * 60

    public struct Shape: Equatable, Sendable {
        /// Weekdays the repeating main alarm keeps. Empty with a skip set means no main alarm.
        public var mainWeekdays: Set<Int>
        /// The skipped weekday's next morning, rung by a fixed alarm while the skip is set.
        public var resume: FireSlot?
        /// The skipped morning, while it is still ahead.
        public var skipped: FireSlot?

        public init(mainWeekdays: Set<Int>, resume: FireSlot?, skipped: FireSlot?) {
            self.mainWeekdays = mainWeekdays
            self.resume = resume
            self.skipped = skipped
        }
    }

    /// The morning a skip would silence: the next ring after `now`. Nil for a one-off alarm,
    /// which is turned off instead.
    public static func nextSkippable(
        hour: Int,
        minute: Int,
        weekdays: Set<Int>,
        now: Date,
        calendar: Calendar
    ) -> FireSlot? {
        guard !weekdays.isEmpty else { return nil }
        return BackupPlanner.occurrences(
            hour: hour,
            minute: minute,
            weekdays: weekdays,
            now: now,
            calendar: calendar,
            horizonDays: 8,
            maxOccurrences: 1
        ).first
    }

    /// The skipped morning while it is still ahead of `now`. Nil when nothing is skipped, the
    /// day is not one of the alarm's days, or its ring time has passed (the skip is over).
    public static func skippedFire(
        dayKey: String?,
        hour: Int,
        minute: Int,
        weekdays: Set<Int>,
        now: Date,
        calendar: Calendar
    ) -> FireSlot? {
        guard let dayKey, !weekdays.isEmpty,
              let day = Self.day(dayKey, calendar: calendar),
              weekdays.contains(calendar.component(.weekday, from: day)),
              let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
              fire > now
        else { return nil }
        return FireSlot(fireDate: fire, dayKey: dayKey)
    }

    /// What AlarmKit should hold for an alarm with this skip. Without an active skip it is the
    /// alarm's own week and nothing else.
    public static func shape(
        hour: Int,
        minute: Int,
        weekdays: Set<Int>,
        skipDayKey: String?,
        now: Date,
        calendar: Calendar
    ) -> Shape {
        guard let skipped = skippedFire(
            dayKey: skipDayKey, hour: hour, minute: minute, weekdays: weekdays, now: now, calendar: calendar
        ) else {
            return Shape(mainWeekdays: weekdays, resume: nil, skipped: nil)
        }
        let weekday = calendar.component(.weekday, from: skipped.fireDate)
        var resume: FireSlot?
        if let start = Self.day(skipped.dayKey, calendar: calendar),
           let nextWeek = calendar.date(byAdding: .day, value: 7, to: start),
           let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: nextWeek) {
            resume = FireSlot(fireDate: fire, dayKey: DayKey.make(fire, calendar: calendar))
        }
        return Shape(mainWeekdays: weekdays.subtracting([weekday]), resume: resume, skipped: skipped)
    }

    /// True when skipping now has to be earned with the mission.
    public static func needsProof(skippedFire: Date, now: Date, window: TimeInterval = proofWindow) -> Bool {
        skippedFire.timeIntervalSince(now) <= window
    }

    /// Start of the day a key names, in `calendar`'s time zone.
    static func day(_ key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        guard let date = calendar.date(from: components) else { return nil }
        // Rejects keys such as 2026-02-31 that the calendar would roll over.
        return DayKey.make(date, calendar: calendar) == key ? calendar.startOfDay(for: date) : nil
    }
}
