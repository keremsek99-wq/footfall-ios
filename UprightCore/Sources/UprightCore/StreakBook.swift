import Foundation

public struct StreakBook: Equatable, Sendable {
    public var dayKeys: Set<String>

    public init(dayKeys: Set<String> = []) {
        self.dayKeys = dayKeys
    }

    public mutating func mark(_ date: Date, calendar: Calendar) {
        dayKeys.insert(DayKey.make(date, calendar: calendar))
    }

    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        dayKeys.contains(DayKey.make(date, calendar: calendar))
    }

    /// Consecutive completed mornings ending today, or ending yesterday when
    /// today is not completed yet. A missed yesterday makes the streak 0.
    public func currentStreak(asOf date: Date, calendar: Calendar) -> Int {
        let today = calendar.startOfDay(for: date)
        var cursor = today
        if !contains(today, calendar: calendar) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return 0 }
            cursor = yesterday
        }
        var count = 0
        while contains(cursor, calendar: calendar) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }
}
