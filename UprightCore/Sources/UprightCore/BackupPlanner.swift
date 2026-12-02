import Foundation

public struct FireSlot: Equatable, Sendable {
    public var fireDate: Date
    public var dayKey: String

    public init(fireDate: Date, dayKey: String) {
        self.fireDate = fireDate
        self.dayKey = dayKey
    }
}

public enum BackupPlanner {
    /// Ten backups three minutes apart: half an hour of ringing after the main alarm.
    public static let backupCount = 10
    public static let spacing: TimeInterval = 180
    /// How far ahead to look for occurrences. Eight days reaches next week's
    /// fire of a once-a-week alarm after today's has passed.
    public static let defaultHorizonDays = 8
    /// Backup chains are armed for this many upcoming mornings, not for every
    /// morning in the horizon. Finishing a mission arms the next ones, and
    /// fewer fixed alarms is the safer side of AlarmKit's undocumented limit.
    public static let defaultMaxOccurrences = 2
    /// AlarmKit's concurrent limit is undocumented. Stay under the counts
    /// shipping apps report as a practical ceiling.
    public static let maxFixedAlarms = 40

    /// Upcoming main fire times inside the horizon.
    /// An empty weekday set is a single next occurrence, not seven one-shots.
    public static func occurrences(
        hour: Int,
        minute: Int,
        weekdays: Set<Int>,
        now: Date,
        calendar: Calendar,
        horizonDays: Int = defaultHorizonDays,
        maxOccurrences: Int = defaultMaxOccurrences
    ) -> [FireSlot] {
        if weekdays.isEmpty {
            guard let next = nextSingleFire(hour: hour, minute: minute, now: now, calendar: calendar) else {
                return []
            }
            return [next]
        }

        let start = calendar.startOfDay(for: now)
        var slots: [FireSlot] = []
        for offset in 0..<max(horizonDays, 0) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let fire = date(on: day, hour: hour, minute: minute, calendar: calendar)
            else { continue }
            let weekday = calendar.component(.weekday, from: day)
            guard weekdays.contains(weekday), fire > now else { continue }
            slots.append(FireSlot(fireDate: fire, dayKey: DayKey.make(fire, calendar: calendar)))
            if slots.count >= max(maxOccurrences, 1) { break }
        }
        return slots
    }

    public static func backupDates(
        after occurrence: Date,
        now: Date,
        count: Int = backupCount,
        spacing: TimeInterval = BackupPlanner.spacing,
        lead: TimeInterval = 5
    ) -> [(index: Int, fire: Date)] {
        guard count > 0, spacing > 0 else { return [] }
        return (1...count).compactMap { index in
            let fire = occurrence.addingTimeInterval(spacing * Double(index))
            guard fire > now.addingTimeInterval(lead) else { return nil }
            return (index, fire)
        }
    }

    public static func capSoonest(_ dates: [Date], limit: Int) -> (kept: [Date], dropped: Int) {
        let ordered = dates.sorted()
        if limit <= 0 { return ([], ordered.count) }
        if ordered.count <= limit { return (ordered, 0) }
        return (Array(ordered.prefix(limit)), ordered.count - limit)
    }

    private static func nextSingleFire(
        hour: Int,
        minute: Int,
        now: Date,
        calendar: Calendar
    ) -> FireSlot? {
        let start = calendar.startOfDay(for: now)
        for offset in 0..<2 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let fire = date(on: day, hour: hour, minute: minute, calendar: calendar)
            else { continue }
            if fire > now {
                return FireSlot(fireDate: fire, dayKey: DayKey.make(fire, calendar: calendar))
            }
        }
        return nil
    }

    private static func date(on day: Date, hour: Int, minute: Int, calendar: Calendar) -> Date? {
        var parts = calendar.dateComponents([.year, .month, .day], from: day)
        parts.hour = hour
        parts.minute = minute
        parts.second = 0
        return calendar.date(from: parts)
    }
}

public enum DayKey {
    public static func make(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}
