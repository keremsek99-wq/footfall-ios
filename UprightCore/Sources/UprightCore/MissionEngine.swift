import Foundation

public struct AdditionProblem: Equatable, Sendable {
    public var left: Int
    public var right: Int

    public init(left: Int, right: Int) {
        self.left = left
        self.right = right
    }

    public var answer: Int { left + right }
}

public struct MathMission: Equatable, Sendable {
    public private(set) var problems: [AdditionProblem]
    public private(set) var index: Int

    public init(seed: UInt64, count: Int = 3) {
        var generator = SplitMix64(state: seed == 0 ? 0xA5A5_F00D_1234_5678 : seed)
        var built: [AdditionProblem] = []
        for _ in 0..<max(count, 1) {
            let left = Int.random(in: 6...18, using: &generator)
            let right = Int.random(in: 6...18, using: &generator)
            built.append(AdditionProblem(left: left, right: right))
        }
        problems = built
        index = 0
    }

    public var isComplete: Bool { index >= problems.count }

    public var current: AdditionProblem? {
        guard problems.indices.contains(index) else { return nil }
        return problems[index]
    }

    /// A correct answer advances. A wrong answer stays on the same problem.
    @discardableResult
    public mutating func submit(_ value: Int) -> Bool {
        guard let current, value == current.answer else { return false }
        index += 1
        return true
    }
}

public enum BarcodeMatch: Equatable, Sendable {
    case empty
    case match
    case mismatch

    public static func compare(scanned: String, registered: String) -> BarcodeMatch {
        let left = normalize(scanned)
        let right = normalize(registered)
        if left.isEmpty || right.isEmpty { return .empty }
        return left == right ? .match : .mismatch
    }

    public static func normalize(_ raw: String) -> String {
        raw.unicodeScalars
            .filter { !CharacterSet.whitespacesAndNewlines.contains($0) }
            .map(String.init)
            .joined()
            .uppercased()
    }
}

public struct SplitMix64: RandomNumberGenerator, Sendable {
    public var state: UInt64

    public init(state: UInt64) {
        self.state = state
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
