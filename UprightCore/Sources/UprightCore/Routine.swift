import Foundation

/// Which steps of the short routine after the mission were ticked on one day.
public struct RoutineDay: Codable, Equatable, Sendable {
    public var dayKey: String
    public var done: Set<Int>

    public init(dayKey: String, done: Set<Int>) {
        self.dayKey = dayKey
        self.done = done
    }
}

/// "First minutes": up to three small steps after the mission. The person can rename them.
public enum Routine {
    public static let defaults = [
        String(localized: "Drink a glass of water"),
        String(localized: "Open the curtains or step outside"),
        String(localized: "Move for one minute")
    ]
    public static let kept = 60

    /// The suggestions as earlier builds stored them, in English. A stored step equal to one of
    /// these is treated as empty, so it shows in the phone's language.
    public static let englishDefaults = [
        "Drink a glass of water",
        "Open the curtains or step outside",
        "Move for one minute"
    ]

    /// What to store: the person's own wording, or empty for a suggestion.
    public static func stored(_ steps: [String]) -> [String] {
        steps.map { step in
            let text = step.trimmingCharacters(in: .whitespacesAndNewlines)
            return englishDefaults.contains(text) || defaults.contains(text) ? "" : step
        }
    }

    /// Empty or blank entries fall back to the default in that position.
    public static func steps(_ custom: [String]?) -> [String] {
        (0..<defaults.count).map { index in
            let text = (custom ?? []).indices.contains(index)
                ? custom![index].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            return text.isEmpty ? defaults[index] : text
        }
    }

    public static func done(_ days: [RoutineDay], dayKey: String) -> Set<Int> {
        days.first { $0.dayKey == dayKey }?.done ?? []
    }

    public static func toggled(_ days: [RoutineDay], dayKey: String, index: Int) -> [RoutineDay] {
        var days = days
        if let i = days.firstIndex(where: { $0.dayKey == dayKey }) {
            if days[i].done.contains(index) { days[i].done.remove(index) } else { days[i].done.insert(index) }
        } else {
            days.append(RoutineDay(dayKey: dayKey, done: [index]))
        }
        return Array(days.suffix(kept))
    }

    /// Days on which every step was ticked.
    public static func completeDays(_ days: [RoutineDay], steps: Int) -> Int {
        days.filter { $0.done.count >= steps }.count
    }
}

/// The last seven days of time to floor, for one line on Home.
public struct WeekSummary: Equatable, Sendable {
    public let mornings: Int
    public let mean: Int
    public let underTarget: Int?

    public init(mornings: Int, mean: Int, underTarget: Int?) {
        self.mornings = mornings
        self.mean = mean
        self.underTarget = underTarget
    }

    public static func make(_ list: [FloorTime], target: Int?, now: Date, calendar: Calendar) -> WeekSummary? {
        guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) else { return nil }
        let week = list.filter { $0.firedAt >= start && $0.firedAt <= now }
        guard !week.isEmpty else { return nil }
        let mean = week.reduce(0) { $0 + $1.seconds } / week.count
        let under = target.map { goal in week.filter { $0.seconds <= goal }.count }
        return WeekSummary(mornings: week.count, mean: mean, underTarget: under)
    }

    public var text: String {
        let count = mornings == 1 ? String(localized: "1 morning") : String(localized: "\(mornings) mornings")
        let average = FloorTimes.clock(mean)
        if let underTarget {
            return String(localized: "Last 7 days: \(count), \(underTarget) under target, average \(average).")
        }
        return String(localized: "Last 7 days: \(count), average \(average).")
    }
}
