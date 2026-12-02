import Foundation

/// Counts steps toward a fixed target. The pedometer reports a running total
/// since the mission opened, so the count never goes down.
public struct StepMission: Equatable, Sendable {
    /// Enough to leave the bedroom. Standing up beside the bed does not reach it.
    public static let morningTarget = 40
    /// The wake check asks for less: it only has to show you are still on your feet.
    public static let wakeCheckTarget = 10

    public let target: Int
    public private(set) var count: Int

    public init(target: Int, count: Int = 0) {
        self.target = max(target, 1)
        self.count = max(count, 0)
    }

    public var isComplete: Bool { count >= target }
    public var remaining: Int { max(target - count, 0) }

    public mutating func record(total steps: Int) {
        count = max(count, steps)
    }
}

public enum PhotoMatch {
    /// Vision feature-print distance between the saved spot and the new photo.
    /// Lower is closer. This limit is a starting value and has not been tuned on a phone.
    public static let maximumDistance: Float = 0.45
    /// After this many photos that do not match, the mission offers sums.
    public static let triesBeforeFallback = 3

    public static func accepts(distance: Float, limit: Float = maximumDistance) -> Bool {
        distance >= 0 && distance <= limit
    }
}

/// The time the mission was finished each morning: when your feet hit the floor.
public enum FloorClock {
    public static let kept = 14

    public static func today(_ marks: [Date], now: Date, calendar: Calendar) -> Date? {
        marks.first { calendar.isDate($0, inSameDayAs: now) }
    }

    /// Average clock time of the recent marks, as minutes after local midnight.
    public static func usualMinutes(from marks: [Date], calendar: Calendar, limit: Int = 7) -> Int? {
        let recent = Array(marks.suffix(max(limit, 1)))
        guard recent.count >= 2 else { return nil }
        let total = recent.reduce(0) { sum, date in
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return sum + (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
        return total / recent.count
    }

    public static func appending(_ date: Date, to marks: [Date]) -> [Date] {
        Array((marks + [date]).suffix(kept))
    }
}
