import Foundation

public struct WakeCheck: Equatable, Sendable {
    public static let followUpDelay: TimeInterval = 5 * 60
    public static let confirmationLead: TimeInterval = 2 * 60

    public var missionCompletedAt: Date

    public init(missionCompletedAt: Date) {
        self.missionCompletedAt = missionCompletedAt
    }

    public var fireDate: Date {
        missionCompletedAt.addingTimeInterval(Self.followUpDelay)
    }

    public var confirmationOpensAt: Date {
        fireDate.addingTimeInterval(-Self.confirmationLead)
    }

    public func decision(at now: Date) -> Decision {
        if now < confirmationOpensAt {
            return .tooEarly(opensAt: confirmationOpensAt)
        }
        return .allowed
    }

    public enum Decision: Equatable, Sendable {
        case tooEarly(opensAt: Date)
        case allowed
    }
}
