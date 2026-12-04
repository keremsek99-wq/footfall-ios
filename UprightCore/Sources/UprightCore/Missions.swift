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
