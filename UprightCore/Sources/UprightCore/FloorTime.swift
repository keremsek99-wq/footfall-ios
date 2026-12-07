import Foundation

/// One morning: when the alarm was due and how long it took to finish the mission.
/// This is the number the app is about.
public struct FloorTime: Codable, Equatable, Sendable {
    public var firedAt: Date
    public var seconds: Int

    public init(firedAt: Date, seconds: Int) {
        self.firedAt = firedAt
        self.seconds = max(seconds, 0)
    }
}

public enum FloorTimes {
    public static let kept = 60
    /// A fire time older than this is not this morning's alarm.
    public static let longest: TimeInterval = 3 * 60 * 60

    /// Where the clock starts: the time the alarm was due. If that is unknown or
    /// too old, the moment the mission was opened. If neither, now.
    public static func start(firedAt: Date?, openedAt: Date?, now: Date) -> Date {
        if let firedAt, firedAt <= now, now.timeIntervalSince(firedAt) <= longest { return firedAt }
        if let openedAt, openedAt <= now, now.timeIntervalSince(openedAt) <= longest { return openedAt }
        return now
    }

    public static func seconds(from start: Date, to now: Date) -> Int {
        max(Int(now.timeIntervalSince(start).rounded()), 0)
    }

    /// One entry per calendar day. A second mission the same morning (a wake
    /// check that rang) does not replace the first.
    public static func appending(_ entry: FloorTime, to list: [FloorTime], calendar: Calendar) -> [FloorTime] {
        if list.contains(where: { calendar.isDate($0.firedAt, inSameDayAs: entry.firedAt) }) { return list }
        return Array((list + [entry]).suffix(kept))
    }

    public static func today(_ list: [FloorTime], now: Date, calendar: Calendar) -> FloorTime? {
        list.last { calendar.isDate($0.firedAt, inSameDayAs: now) }
    }

    /// Mean of the most recent mornings before today.
    public static func usual(_ list: [FloorTime], now: Date, calendar: Calendar, limit: Int = 7) -> Int? {
        let earlier = list.filter { !calendar.isDate($0.firedAt, inSameDayAs: now) }.suffix(max(limit, 1))
        guard !earlier.isEmpty else { return nil }
        return earlier.reduce(0) { $0 + $1.seconds } / earlier.count
    }

    public static func best(_ list: [FloorTime]) -> Int? {
        list.map(\.seconds).min()
    }

    public static func recent(_ list: [FloorTime], count: Int = 7) -> [FloorTime] {
        Array(list.suffix(max(count, 1)))
    }

    /// "0:45", "2:10", "1:02:03".
    public static func clock(_ seconds: Int) -> String {
        let s = max(seconds, 0)
        let hours = s / 3600
        let minutes = (s % 3600) / 60
        let rest = s % 60
        if hours > 0 {
            return "\(hours):" + twoDigits(minutes) + ":" + twoDigits(rest)
        }
        return "\(minutes):" + twoDigits(rest)
    }

    /// "45 seconds", "2 minutes 10 seconds". For VoiceOver and sentences.
    public static func spoken(_ seconds: Int) -> String {
        let s = max(seconds, 0)
        let minutes = s / 60
        let rest = s % 60
        let minuteText = minutes == 1 ? String(localized: "1 minute") : String(localized: "\(minutes) minutes")
        let secondText = rest == 1 ? String(localized: "1 second") : String(localized: "\(rest) seconds")
        if minutes == 0 { return secondText }
        if rest == 0 { return minuteText }
        return String(localized: "\(minuteText) \(secondText)")
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }
}

/// How steady the moment the person is on their feet is: alarm time plus time to floor,
/// as a time of day, over recent mornings. Sleep regularity is linked to health more
/// strongly than sleep length (Windred et al., SLEEP 2024), so this is the second number
/// Footfall shows after the time to floor.
public struct WakeRegularity: Equatable, Sendable {
    public enum Level: Equatable, Sendable { case steady, shifting, irregular }

    public static let minimumMornings = 3
    /// Spread up to this many minutes counts as steady.
    public static let steadyMinutes = 15
    /// Spread above this many minutes counts as irregular.
    public static let irregularMinutes = 45

    public let mornings: Int
    /// Average time of day on the feet, in minutes after midnight.
    public let averageMinute: Int
    /// Mean distance from that average, in minutes.
    public let spreadMinutes: Int
    /// Weekend average minus weekday average, in minutes. Nil without both.
    public let weekendShiftMinutes: Int?

    public var level: Level {
        if spreadMinutes <= Self.steadyMinutes { return .steady }
        if spreadMinutes > Self.irregularMinutes { return .irregular }
        return .shifting
    }

    /// Mornings from the last `days` days, today included. Nil below `minimumMornings`.
    public static func make(_ list: [FloorTime], now: Date, calendar: Calendar, days: Int = 14) -> WakeRegularity? {
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now)) else { return nil }
        let recent = list.filter { $0.firedAt >= start && $0.firedAt <= now.addingTimeInterval(FloorTimes.longest) }
        guard recent.count >= minimumMornings else { return nil }
        let minutes = recent.map { minuteOfDay($0, calendar: calendar) }
        let average = Double(minutes.reduce(0, +)) / Double(minutes.count)
        let spread = minutes.map { abs(Double($0) - average) }.reduce(0, +) / Double(minutes.count)
        let weekend = recent.filter { calendar.isDateInWeekend($0.firedAt) }.map { minuteOfDay($0, calendar: calendar) }
        let weekday = recent.filter { !calendar.isDateInWeekend($0.firedAt) }.map { minuteOfDay($0, calendar: calendar) }
        var shift: Int?
        if !weekend.isEmpty, !weekday.isEmpty {
            let w = Double(weekend.reduce(0, +)) / Double(weekend.count)
            let d = Double(weekday.reduce(0, +)) / Double(weekday.count)
            shift = Int((w - d).rounded())
        }
        return WakeRegularity(
            mornings: recent.count,
            averageMinute: Int(average.rounded()),
            spreadMinutes: Int(spread.rounded()),
            weekendShiftMinutes: shift
        )
    }

    /// "07:05".
    public static func clockTime(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    private static func minuteOfDay(_ entry: FloorTime, calendar: Calendar) -> Int {
        let up = entry.firedAt.addingTimeInterval(TimeInterval(entry.seconds))
        let c = calendar.dateComponents([.hour, .minute], from: up)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

extension FloorTimes {
    /// Mornings at or under the target in the last `days` days. Nil without a target or mornings.
    public static func underTarget(_ list: [FloorTime], target: Int?, now: Date, calendar: Calendar, days: Int = 30) -> (under: Int, total: Int)? {
        guard let target,
              let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now)) else { return nil }
        let recent = list.filter { $0.firedAt >= start }
        guard !recent.isEmpty else { return nil }
        return (recent.filter { $0.seconds <= target }.count, recent.count)
    }
}
