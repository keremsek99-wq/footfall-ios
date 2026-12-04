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
