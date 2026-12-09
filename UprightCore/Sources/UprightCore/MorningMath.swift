import Foundation

/// One answer to "how long until you're out of bed". `minutes` is the figure used
/// for estimates; the label is what the person picked and what the app shows back.
public struct UpTimeAnswer: Equatable, Sendable {
    public let label: String
    public let minutes: Int

    public init(_ label: String, _ minutes: Int) {
        self.label = label
        self.minutes = minutes
    }
}

/// Every estimate in onboarding and on the paywall comes from here, from the person's
/// own answer. Nothing is compared with other people.
public enum MorningMath {
    public static let answers: [UpTimeAnswer] = [
        UpTimeAnswer(String(localized: "Under 5 minutes"), 3),
        UpTimeAnswer(String(localized: "5–15 minutes"), 10),
        UpTimeAnswer(String(localized: "15–30 minutes"), 22),
        UpTimeAnswer(String(localized: "Over 30 minutes"), 40)
    ]

    /// Target times offered, in seconds.
    public static let targetChoices = [60, 120, 300, 600]

    /// The picked answer in lower case, for "From 5–15 minutes to 2:00".
    /// The answer as it reads mid-sentence: only the first letter is lowered, so German
    /// nouns keep their capital ("unter 5 Minuten").
    public static func label(forMinutes minutes: Int) -> String? {
        answers.first { $0.minutes == minutes }.map(\.label).map { text in
            guard let first = text.first else { return text }
            return first.lowercased() + text.dropFirst()
        }
    }

    public static func hoursPerYear(minutesPerMorning minutes: Int) -> Int {
        max(minutes, 0) * 365 / 60
    }

    public static func daysPerYear(minutesPerMorning minutes: Int) -> Int {
        max(minutes, 0) * 365 / (60 * 24)
    }

    /// Hours a year between the current answer and the target.
    public static func hoursBack(currentMinutes: Int, targetSeconds: Int) -> Int {
        max(currentMinutes * 60 - targetSeconds, 0) * 365 / 3600
    }

    /// Up to three targets, all shorter than the current answer.
    public static func targets(forMinutes minutes: Int) -> [Int] {
        let shorter = targetChoices.filter { $0 < minutes * 60 }
        return Array((shorter.isEmpty ? [targetChoices[0]] : shorter).suffix(3))
    }

    /// The longest offered target that at least halves the current answer.
    public static func recommendedTarget(forMinutes minutes: Int) -> Int {
        let offered = targets(forMinutes: minutes)
        return offered.last { $0 <= minutes * 60 / 2 } ?? offered[0]
    }
}

/// The lines under the time on the dawn screen.
public enum FloorVerdict {
    public static func lines(today: Int, usual: Int?, target: Int?) -> [String] {
        var lines: [String] = []
        if let target {
            if today <= target {
                lines.append(String(localized: "Under your \(FloorTimes.clock(target)) target."))
            } else {
                lines.append(String(localized: "\(FloorTimes.spoken(today - target)) over your \(FloorTimes.clock(target)) target."))
            }
        }
        if let usual {
            let gain = usual - today
            if abs(gain) < 5 {
                lines.append(String(localized: "Right on your usual \(FloorTimes.clock(usual))."))
            } else if gain > 0 {
                lines.append(String(localized: "\(FloorTimes.spoken(gain)) faster than your usual \(FloorTimes.clock(usual))."))
            } else {
                lines.append(String(localized: "\(FloorTimes.spoken(-gain)) slower than your usual \(FloorTimes.clock(usual))."))
            }
        } else {
            lines.append(String(localized: "Your first timed morning. Tomorrow you race it."))
        }
        return lines
    }
}

public enum TrialMath {
    /// A day before the trial ends, if that is still ahead.
    public static func reminderDate(trialEnds: Date, now: Date, lead: TimeInterval = 86_400) -> Date? {
        let fire = trialEnds.addingTimeInterval(-lead)
        return fire > now ? fire : nil
    }
}
