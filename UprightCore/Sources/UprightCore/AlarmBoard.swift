import Foundation

/// What the Lock Screen, Home Screen and StandBy widgets show: when Footfall rings next
/// and whether that morning is covered. The app writes it whenever its alarms change.
/// The widget extension works the timeline out from it, so it moves on after each ring
/// without the app running.
public struct AlarmBoard: Codable, Equatable, Sendable {
    public struct Alarm: Codable, Equatable, Sendable {
        public var hour: Int
        public var minute: Int
        /// Calendar weekdays, 1 = Sunday. Empty: a one-off alarm.
        public var weekdays: Set<Int>
        /// When the last armed backup rings. See `BackupCoverage`.
        public var backupUntil: Date?
        /// A morning that stays quiet (`SkipPlan`), as a day key. Optional so older boards still load.
        public var skipDay: String?

        public init(hour: Int, minute: Int, weekdays: Set<Int>, backupUntil: Date?, skipDay: String? = nil) {
            self.hour = hour
            self.minute = minute
            self.weekdays = weekdays
            self.backupUntil = backupUntil
            self.skipDay = skipDay
        }

        /// Next ring strictly after `date`, passing over a skipped morning. Same rule as the app's alarm list.
        public func nextFire(after date: Date, calendar: Calendar) -> Date? {
            NextRing.after(date, hour: hour, minute: minute, weekdays: weekdays, skipDay: skipDay, calendar: calendar)
        }
    }

    public enum Status: Equatable, Sendable {
        case noAlarm
        /// Rings at the date, with backups armed through that morning.
        case ready(Date)
        /// Rings at the date, but no backup chain covers that morning.
        case unarmed(Date)
        /// The app's last change did not schedule, or the alarm permission is off.
        case blocked(Date?)

        public var fire: Date? {
            switch self {
            case .noAlarm: return nil
            case .ready(let date), .unarmed(let date): return date
            case .blocked(let date): return date
            }
        }

        public var isReady: Bool {
            if case .ready = self { return true }
            return false
        }
    }

    public enum Day: Equatable, Sendable {
        case today, tomorrow, later
    }

    /// Enabled alarms only.
    public var alarms: [Alarm]
    /// Mirrors the warning on Home: the last change did not schedule or the permission is off.
    public var blocked: Bool

    public init(alarms: [Alarm] = [], blocked: Bool = false) {
        self.alarms = alarms
        self.blocked = blocked
    }

    /// What Home would say at `date`.
    public func status(at date: Date, calendar: Calendar) -> Status {
        let next = alarms
            .compactMap { alarm in alarm.nextFire(after: date, calendar: calendar).map { (alarm, $0) } }
            .min { $0.1 < $1.1 }
        if blocked { return .blocked(next?.1) }
        guard let (alarm, fire) = next else { return .noAlarm }
        return BackupCoverage.coversNextMorning(backupUntil: alarm.backupUntil, nextFire: fire)
            ? .ready(fire) : .unarmed(fire)
    }

    /// Times after `date` when the widget's text can change, sorted, at most `limit`:
    /// each ring (the next alarm takes over) and each midnight up to the last ring
    /// ("Wednesday" becomes "Tomorrow", then "Today").
    public func changes(after date: Date, calendar: Calendar, limit: Int = 12) -> [Date] {
        guard limit > 0 else { return [] }
        var moments = Set<Date>()
        for alarm in alarms {
            var cursor = date
            for _ in 0..<limit {
                guard let fire = alarm.nextFire(after: cursor, calendar: calendar) else { break }
                moments.insert(fire)
                cursor = fire
            }
        }
        if let last = moments.max() {
            var day = calendar.startOfDay(for: date)
            while let next = calendar.date(byAdding: .day, value: 1, to: day), next <= last {
                moments.insert(next)
                day = next
            }
        }
        return Array(moments.filter { $0 > date }.sorted().prefix(limit))
    }

    /// "Today", "Tomorrow" or a later day for a ring, seen from `now`.
    public static func day(of fire: Date, at now: Date, calendar: Calendar) -> Day {
        if calendar.isDate(fire, inSameDayAs: now) { return .today }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(fire, inSameDayAs: tomorrow) { return .tomorrow }
        return .later
    }
}

/// The next ring of an alarm, shared by the app's list and the widgets.
public enum NextRing {
    /// Strictly after `date`. A skipped morning is passed over; once its time has gone by,
    /// the skip no longer changes anything.
    public static func after(
        _ date: Date,
        hour: Int,
        minute: Int,
        weekdays: Set<Int>,
        skipDay: String?,
        calendar: Calendar
    ) -> Date? {
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        if weekdays.isEmpty {
            return calendar.nextDate(after: date, matching: comps, matchingPolicy: .nextTime)
        }
        let first = weekdays.compactMap { day -> Date? in
            var c = comps
            c.weekday = day
            return calendar.nextDate(after: date, matching: c, matchingPolicy: .nextTime)
        }.min()
        guard let first, let skipDay, DayKey.make(first, calendar: calendar) == skipDay else { return first }
        return after(first, hour: hour, minute: minute, weekdays: weekdays, skipDay: nil, calendar: calendar)
    }
}
