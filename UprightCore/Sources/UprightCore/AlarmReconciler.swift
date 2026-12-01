import Foundation

public struct DesiredAlarm: Equatable, Sendable {
    public var id: UUID
    public var fingerprint: String

    public init(id: UUID, fingerprint: String) {
        self.id = id
        self.fingerprint = fingerprint
    }
}

public struct LiveAlarm: Equatable, Sendable {
    public var id: UUID
    public var fingerprint: String
    public var isAlerting: Bool

    public init(id: UUID, fingerprint: String, isAlerting: Bool) {
        self.id = id
        self.fingerprint = fingerprint
        self.isAlerting = isAlerting
    }
}

public struct ReconcileAction: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case schedule
        case cancel
        case stop
        case leave
    }

    public var id: UUID
    public var kind: Kind

    public init(id: UUID, kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

public enum AlarmReconciler {
    /// Maintenance sync. A ringing alarm is left alone even when it is no
    /// longer in the desired set, because cancelling it mid-alert drops the
    /// system UI out from under the person.
    public static func plan(desired: [DesiredAlarm], live: [LiveAlarm]) -> [ReconcileAction] {
        let desiredByID = Dictionary(desired.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let liveByID = Dictionary(live.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var actions: [ReconcileAction] = []

        for item in desired {
            if let existing = liveByID[item.id] {
                if existing.isAlerting || existing.fingerprint == item.fingerprint {
                    actions.append(ReconcileAction(id: item.id, kind: .leave))
                } else {
                    actions.append(ReconcileAction(id: item.id, kind: .schedule))
                }
            } else {
                actions.append(ReconcileAction(id: item.id, kind: .schedule))
            }
        }

        for item in live where desiredByID[item.id] == nil {
            actions.append(ReconcileAction(id: item.id, kind: item.isAlerting ? .leave : .cancel))
        }
        return actions
    }

    /// Mission finished or wake check confirmed. Silence anything in this
    /// set. Alerting ids are stopped; the rest are cancelled.
    public static func dismiss(_ ids: [UUID], alerting: Set<UUID>) -> [ReconcileAction] {
        ids.map { id in
            ReconcileAction(id: id, kind: alerting.contains(id) ? .stop : .cancel)
        }
    }
}
