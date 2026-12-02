import Foundation

/// A morning task the alarm will not end without.
/// Sensor work stays outside this type. The app feeds it events.
public protocol WakeMission {
    var isComplete: Bool { get }
}

public enum MissionID: String, Codable, CaseIterable, Identifiable, Sendable {
    case anchor
    case math
    case steps
    case photo
    case steady
    case memory
    case commitment

    public var id: String { rawValue }

    /// First-run choices. The anchor stays the default. The rest are picked per alarm.
    public static let starter: [MissionID] = [.anchor, .math]

    public var needsSensor: Bool {
        switch self {
        case .steps, .photo, .steady: return true
        case .anchor, .math, .memory, .commitment: return false
        }
    }
}

public enum MissionDifficulty: String, Codable, CaseIterable, Identifiable, Sendable {
    case light
    case steady
    case hard

    public var id: String { rawValue }
}

public struct MissionRecipe: Equatable, Sendable {
    public var primary: MissionID
    public var chained: MissionID?
    public var difficulty: MissionDifficulty

    public init(primary: MissionID, chained: MissionID?, difficulty: MissionDifficulty) {
        self.primary = primary
        self.chained = chained
        self.difficulty = difficulty
    }

    /// Primary, then a different second mission. A copy of the primary is dropped.
    public var lineup: [MissionID] {
        var ids = [primary]
        if let chained, chained != primary {
            ids.append(chained)
        }
        return ids
    }

    public func blocksSave(hasAnchor: Bool) -> Bool {
        lineup.contains(.anchor) && !hasAnchor
    }
}

public struct MissionChain: Equatable, Sendable {
    public private(set) var steps: [MissionID]
    public private(set) var index: Int

    /// A step that is not ready becomes three sums. Two sums in a row collapse into one.
    public init(recipe: MissionRecipe, ready: (MissionID) -> Bool) {
        var built: [MissionID] = []
        for id in recipe.lineup {
            let resolved: MissionID = ready(id) ? id : .math
            if resolved == .math, built.last == .math { continue }
            built.append(resolved)
        }
        steps = built.isEmpty ? [.math] : built
        index = 0
    }

    public var current: MissionID? {
        steps.indices.contains(index) ? steps[index] : nil
    }

    public var isComplete: Bool { index >= steps.count }

    public var positionLabel: String {
        "\(min(index + 1, steps.count)) of \(steps.count)"
    }

    public mutating func finishCurrent() {
        guard !isComplete else { return }
        index += 1
    }

    /// The current sensor cannot be used. That step becomes three sums.
    public mutating func sensorUnavailable() {
        guard steps.indices.contains(index), steps[index] != .math else { return }
        steps[index] = .math
    }
}

public struct StepMission: WakeMission, Equatable, Sendable {
    public var target: Int
    public private(set) var count: Int

    public init(difficulty: MissionDifficulty, count: Int = 0) {
        target = Self.target(for: difficulty)
        self.count = count
    }

    public var isComplete: Bool { count >= target }

    public mutating func record(total steps: Int) {
        count = max(count, steps)
    }

    public static func target(for difficulty: MissionDifficulty) -> Int {
        switch difficulty {
        case .light: return 20
        case .steady: return 40
        case .hard: return 80
        }
    }
}

public struct SteadyHold: WakeMission, Equatable, Sendable {
    public var required: TimeInterval
    public private(set) var held: TimeInterval

    public init(difficulty: MissionDifficulty, held: TimeInterval = 0) {
        required = Self.required(for: difficulty)
        self.held = held
    }

    public var isComplete: Bool { held >= required }

    /// Upright time accumulates. A tilt clears it. You cannot lean the phone and wait.
    public mutating func apply(upright: Bool, dt: TimeInterval) {
        guard dt > 0 else { return }
        if upright {
            held += dt
        } else {
            held = 0
        }
    }

    public static func required(for difficulty: MissionDifficulty) -> TimeInterval {
        switch difficulty {
        case .light: return 8
        case .steady: return 15
        case .hard: return 25
        }
    }

    /// Device-motion gravity. Portrait, screen facing you: y is near -1.
    public static func isUpright(x: Double, y: Double, z: Double) -> Bool {
        y < -0.75 && abs(x) < 0.45 && abs(z) < 0.5
    }
}

public struct MemoryRound: WakeMission, Equatable, Sendable {
    public var sequence: [Int]
    public private(set) var progress: Int

    public init(sequence: [Int], progress: Int = 0) {
        self.sequence = sequence
        self.progress = progress
    }

    public var isComplete: Bool {
        !sequence.isEmpty && progress >= sequence.count
    }

    /// A correct pad advances. A wrong pad returns to the start of the same sequence.
    @discardableResult
    public mutating func tap(_ pad: Int) -> Bool {
        guard sequence.indices.contains(progress) else { return false }
        guard sequence[progress] == pad else {
            progress = 0
            return false
        }
        progress += 1
        return true
    }

    public static func length(for difficulty: MissionDifficulty) -> Int {
        switch difficulty {
        case .light: return 3
        case .steady: return 4
        case .hard: return 6
        }
    }

    public static func make(difficulty: MissionDifficulty, seed: UInt64) -> MemoryRound {
        var generator = SplitMix64(state: seed == 0 ? 0xA5A5_F00D_1234_5678 : seed)
        let count = length(for: difficulty)
        var sequence: [Int] = []
        for _ in 0..<count {
            sequence.append(Int.random(in: 0...3, using: &generator))
        }
        return MemoryRound(sequence: sequence)
    }
}

public enum CommitmentMatch {
    public static func normalize(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    public static func isUsable(_ sentence: String) -> Bool {
        normalize(sentence).count >= 8
    }

    public static func matches(typed: String, expected: String) -> Bool {
        let goal = normalize(expected)
        guard isUsable(goal) else { return false }
        return normalize(typed) == goal
    }
}

public enum PhotoMatch {
    /// Vision feature-print distance. Lower is closer. Equal to the limit still matches.
    public static func maximumDistance(for difficulty: MissionDifficulty) -> Float {
        switch difficulty {
        case .light: return 0.70
        case .steady: return 0.45
        case .hard: return 0.28
        }
    }

    public static func accepts(distance: Float, difficulty: MissionDifficulty) -> Bool {
        distance >= 0 && distance <= maximumDistance(for: difficulty)
    }
}

public enum FloorClock {
    public static func today(_ marks: [Date], now: Date, calendar: Calendar) -> Date? {
        marks.last { calendar.isDate($0, inSameDayAs: now) }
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
}
