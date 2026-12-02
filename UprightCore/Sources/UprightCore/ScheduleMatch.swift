import Foundation

/// The part of an AlarmKit schedule this app can compare. AlarmKit does not
/// store our fingerprint string, so the live schedule is matched against the plan.
public enum AlarmScheduleShape: Equatable, Sendable {
    case fixed(Date)
    case relative(hour: Int, minute: Int, weekdays: Set<Int>)
}

public enum ScheduleMatch {
    public static let unmatched = "unmatched"

    /// Fingerprint for one live alarm. A match copies the desired plan's fingerprint
    /// so AlarmReconciler leaves it. Anything else is `unmatched`, which asks for a
    /// new schedule when the id is still desired, and a cancel when it is not.
    public static func fingerprint(id: UUID, shape: AlarmScheduleShape?, desired: [PlannedAlarm]) -> String {
        guard let shape, let plan = desired.first(where: { $0.id == id }), matches(shape, plan: plan) else {
            return unmatched
        }
        return plan.fingerprint
    }

    public static func matches(_ shape: AlarmScheduleShape, plan: PlannedAlarm) -> Bool {
        switch plan.kind {
        case .main:
            guard case .relative(let hour, let minute, let weekdays) = shape,
                  let fields = mainFields(plan.fingerprint) else { return false }
            return hour == fields.hour && minute == fields.minute && weekdays == fields.weekdays
        case .backup, .wake:
            guard let fire = plan.fireDate, case .fixed(let date) = shape else { return false }
            return abs(date.timeIntervalSince(fire)) < 1
        }
    }

    static func mainFields(_ fingerprint: String) -> (hour: Int, minute: Int, weekdays: Set<Int>)? {
        let parts = fingerprint.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0] == "main" else { return nil }
        let clock = parts[1].split(separator: ":")
        guard clock.count == 2, let hour = Int(clock[0]), let minute = Int(clock[1]) else { return nil }
        if parts[2].isEmpty { return (hour, minute, []) }
        let weekdays = Set(parts[2].split(separator: ",").compactMap { Int($0) })
        guard !weekdays.isEmpty else { return nil }
        return (hour, minute, weekdays)
    }
}
