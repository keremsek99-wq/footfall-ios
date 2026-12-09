import Foundation

/// Sleep before an alarm morning, from Health samples.
public enum SleepNight {
    /// The night before an alarm: from 15 hours before it to 30 minutes after.
    public static func window(before firedAt: Date) -> DateInterval {
        DateInterval(start: firedAt.addingTimeInterval(-15 * 3600), end: firedAt.addingTimeInterval(30 * 60))
    }

    /// Less than this is a tracker that was off for most of the night, not a night's sleep.
    public static let minimum: TimeInterval = 2 * 3600

    /// Seconds asleep in the window before `firedAt`. Overlapping samples (a watch and an app
    /// writing the same night) count once. Nil when under `minimum`.
    public static func asleepSeconds(_ intervals: [DateInterval], before firedAt: Date) -> TimeInterval? {
        let window = window(before: firedAt)
        let clipped = intervals
            .compactMap { $0.intersection(with: window) }
            .filter { $0.duration > 0 }
            .sorted { $0.start < $1.start }
        var total: TimeInterval = 0
        var current: DateInterval?
        for interval in clipped {
            if let open = current, interval.start <= open.end {
                current = DateInterval(start: open.start, end: max(open.end, interval.end))
            } else {
                if let open = current { total += open.duration }
                current = interval
            }
        }
        if let open = current { total += open.duration }
        return total >= minimum ? total : nil
    }
}

/// How the night's sleep length goes with time to floor the next morning.
/// Two groups, split at 7 hours: the adult minimum in the AASM and Sleep Research Society
/// consensus (Watson et al., SLEEP 2015). Short sleep deepens sleep inertia
/// (Tassi & Muzet 2000; Hilditch & McHill 2019).
public struct SleepLink: Equatable, Sendable {
    public struct Pair: Equatable, Sendable {
        public var sleep: TimeInterval
        public var seconds: Int

        public init(sleep: TimeInterval, seconds: Int) {
            self.sleep = sleep
            self.seconds = seconds
        }
    }

    public enum Verdict: Equatable, Sendable {
        /// Not enough mornings on one side of 7 hours.
        case needsMore
        /// After short nights, getting up takes this many seconds longer.
        case slowerAfterShort(Int)
        case noClearDifference
    }

    public static let split: TimeInterval = 7 * 3600
    public static let minimumEachSide = 2
    /// A difference worth naming: at least 20 seconds and 15 %.
    static let minimumGap = 20
    static let minimumShare = 0.15

    public var nights: Int
    public var averageSleep: TimeInterval
    /// Mean time to floor after 7 hours or more. Nil under `minimumEachSide` mornings.
    public var afterLong: Int?
    /// Mean time to floor after less than 7 hours. Nil under `minimumEachSide` mornings.
    public var afterShort: Int?

    public var verdict: Verdict {
        guard let afterLong, let afterShort else { return .needsMore }
        let gap = afterShort - afterLong
        if gap >= Self.minimumGap, Double(gap) >= Double(afterLong) * Self.minimumShare {
            return .slowerAfterShort(gap)
        }
        return .noClearDifference
    }

    /// Nil when no morning has sleep data.
    public static func make(_ pairs: [Pair]) -> SleepLink? {
        guard !pairs.isEmpty else { return nil }
        let long = pairs.filter { $0.sleep >= split }.map(\.seconds)
        let short = pairs.filter { $0.sleep < split }.map(\.seconds)
        func mean(_ values: [Int]) -> Int? {
            values.count >= minimumEachSide ? Int((Double(values.reduce(0, +)) / Double(values.count)).rounded()) : nil
        }
        return SleepLink(
            nights: pairs.count,
            averageSleep: pairs.map(\.sleep).reduce(0, +) / Double(pairs.count),
            afterLong: mean(long),
            afterShort: mean(short)
        )
    }

    /// "6 h 48 min", for averages.
    public static func hoursText(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        return String(localized: "\(minutes / 60) h \(minutes % 60) min")
    }
}
