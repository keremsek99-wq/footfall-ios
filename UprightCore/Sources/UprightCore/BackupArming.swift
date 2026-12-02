import Foundation

public struct BackupAttempt: Equatable, Sendable {
    public var id: UUID
    public var fire: Date
    /// Ringing alarms stay registered. A failed schedule does not count as armed.
    public var alerting: Bool
    public var scheduled: Bool

    public init(id: UUID, fire: Date, alerting: Bool, scheduled: Bool) {
        self.id = id
        self.fire = fire
        self.alerting = alerting
        self.scheduled = scheduled
    }
}

public struct BackupArming: Equatable, Sendable {
    public var ids: [UUID]
    public var cancel: [UUID]
    public var until: Date?

    public init(ids: [UUID], cancel: [UUID], until: Date?) {
        self.ids = ids
        self.cancel = cancel
        self.until = until
    }
}

public enum BackupArmingPlan {
    /// Decides which backup ids are armed and which previous ids may be cancelled.
    /// Nothing is cancelled until every new backup schedule has succeeded, unless
    /// the desired set is empty. A partial failure keeps the previous ids. A ringing id is never cancelled.
    public static func merge(
        previous: [UUID],
        previousUntil: Date?,
        desired: [BackupAttempt],
        alerting: Set<UUID>
    ) -> BackupArming {
        if desired.isEmpty {
            let ids = previous.filter { alerting.contains($0) }
            let cancel = previous.filter { !alerting.contains($0) }
            return BackupArming(ids: ids, cancel: cancel, until: nil)
        }

        let anyNewSchedule = desired.contains { $0.scheduled && !$0.alerting }
        if !anyNewSchedule {
            return BackupArming(ids: previous, cancel: [], until: previousUntil)
        }

        let outstanding = desired.contains { !$0.alerting && !$0.scheduled }
        if outstanding {
            var ids = desired.filter { $0.scheduled || $0.alerting }.map(\.id)
            for id in previous where !ids.contains(id) {
                ids.append(id)
            }
            return BackupArming(ids: ids, cancel: [], until: previousUntil)
        }

        var ids = desired.filter { $0.scheduled || $0.alerting }.map(\.id)
        for id in previous where alerting.contains(id) && !ids.contains(id) {
            ids.append(id)
        }
        let kept = Set(ids)
        let cancel = previous.filter { !kept.contains($0) && !alerting.contains($0) }
        let until = desired.filter { $0.scheduled || $0.alerting }.map(\.fire).max()
        return BackupArming(ids: ids, cancel: cancel, until: until)
    }
}

public enum BackupChainGuard {
    /// Stored backup ids stay until every replacement that still needs a schedule has succeeded.
    /// `proposed` must already exclude ringing alarms.
    public static func cancellable(
        proposed: [UUID],
        protected: Set<UUID>,
        needed: Set<UUID>,
        scheduled: Set<UUID>
    ) -> [UUID] {
        let ready = needed.isSubset(of: scheduled)
        return proposed.filter { id in
            if protected.contains(id) && !ready { return false }
            return true
        }
    }
}

public enum BackupCoverage {
    /// The last armed backup has to fall after the next main fire.
    /// A missing or earlier `backupUntil` means that morning has no backup chain.
    public static func coversNextMorning(backupUntil: Date?, nextFire: Date) -> Bool {
        guard let backupUntil else { return false }
        return backupUntil > nextFire
    }

    /// True when the plan wants a backup later than the last one armed.
    /// Nothing wanted means nothing to add.
    public static func needsTopUp(backupUntil: Date?, wanted: Date?) -> Bool {
        guard let wanted else { return false }
        guard let backupUntil else { return true }
        return wanted > backupUntil
    }
}
