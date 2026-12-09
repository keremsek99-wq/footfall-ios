import Foundation

/// The gap the alarms themselves plan between weekday and weekend wake-up times.
/// A late weekend wake-up shifts the body clock and makes Monday harder ("social jetlag",
/// Wittmann et al., Chronobiology International 2006). Insights shows the gap that happened;
/// this flags the gap being set up, in the alarm editor.
public enum WeekendPlan {
    public struct Alarm: Equatable, Sendable {
        /// Minutes after midnight.
        public var minute: Int
        /// Calendar weekdays, 1 = Sunday.
        public var weekdays: Set<Int>

        public init(minute: Int, weekdays: Set<Int>) {
            self.minute = minute
            self.weekdays = weekdays
        }
    }

    /// Gaps from this size are named.
    public static let noticeMinutes = 60

    /// The weekend weekdays of this calendar's region (Saturday and Sunday in most).
    public static func weekendDays(calendar: Calendar) -> Set<Int> {
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12)) ?? Date()
        return Set((0..<7).compactMap { offset -> Int? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  calendar.isDateInWeekend(day) else { return nil }
            return calendar.component(.weekday, from: day)
        })
    }

    public enum Gap: Equatable, Sendable {
        /// The alarm being edited is the weekend one, this many minutes after the weekday alarm.
        case thisIsLater(Int)
        /// The alarm being edited is the weekday one; the weekend alarm is this many minutes later.
        case weekendIsLater(Int)
    }

    /// Nil unless one alarm is weekend-only, the other weekday-only, and the weekend one is
    /// at least `noticeMinutes` later. Compares with the earliest alarm on the other side.
    public static func gap(editing: Alarm, others: [Alarm], calendar: Calendar) -> Gap? {
        let weekend = weekendDays(calendar: calendar)
        func weekendOnly(_ alarm: Alarm) -> Bool { !alarm.weekdays.isEmpty && alarm.weekdays.isSubset(of: weekend) }
        func workdaysOnly(_ alarm: Alarm) -> Bool { !alarm.weekdays.isEmpty && alarm.weekdays.isDisjoint(with: weekend) }
        if weekendOnly(editing), let weekday = others.filter(workdaysOnly).map(\.minute).min() {
            let minutes = editing.minute - weekday
            return minutes >= noticeMinutes ? .thisIsLater(minutes) : nil
        }
        if workdaysOnly(editing), let weekendMinute = others.filter(weekendOnly).map(\.minute).min() {
            let minutes = weekendMinute - editing.minute
            return minutes >= noticeMinutes ? .weekendIsLater(minutes) : nil
        }
        return nil
    }

    /// "2 h 30 min", "2 h", "45 min".
    public static func durationText(minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h == 0 { return String(localized: "\(m) min") }
        if m == 0 { return String(localized: "\(h) h") }
        return String(localized: "\(h) h \(m) min")
    }
}
