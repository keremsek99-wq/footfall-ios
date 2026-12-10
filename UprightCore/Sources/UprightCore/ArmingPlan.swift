import Foundation

public enum PlannedKind: String, Equatable, Sendable {
    case main
    case backup
    case wake
}

public struct PlannedAlarm: Equatable, Sendable {
    public var id: UUID
    /// The saved alarm this system alarm belongs to. Backup ids are derived, so they are not the owner id.
    public var ownerID: UUID
    public var kind: PlannedKind
    public var fingerprint: String
    public var fireDate: Date?
    public var dayKey: String?
    /// Position in the morning's chain: 0 is the main alarm, n is backup n. 0 for a wake check.
    public var ring: Int

    public init(id: UUID, ownerID: UUID, kind: PlannedKind, fingerprint: String, fireDate: Date?, dayKey: String?, ring: Int = 0) {
        self.id = id
        self.ownerID = ownerID
        self.kind = kind
        self.fingerprint = fingerprint
        self.fireDate = fireDate
        self.dayKey = dayKey
        self.ring = ring
    }
}

public enum ArmingPlan {
    /// What AlarmKit should hold for one saved alarm.
    /// The main alarm is one repeating (or one fixed) registration.
    /// Backups are fixed alarms for the next `maxOccurrences` mornings,
    /// including tomorrow, so a closed app does not leave the next morning
    /// with only the main alarm.
    public static func make(
        alarmID: UUID,
        hour: Int,
        minute: Int,
        weekdays: Set<Int>,
        now: Date,
        calendar: Calendar,
        horizonDays: Int = BackupPlanner.defaultHorizonDays,
        maxOccurrences: Int = BackupPlanner.defaultMaxOccurrences,
        excludeBackupDayKeys: Set<String> = [],
        lead: TimeInterval = 5
    ) -> [PlannedAlarm] {
        let slots = BackupPlanner.occurrences(
            hour: hour,
            minute: minute,
            weekdays: weekdays,
            now: now,
            calendar: calendar,
            horizonDays: horizonDays,
            maxOccurrences: maxOccurrences
        )
        let weekdayList = weekdays.sorted().map(String.init).joined(separator: ",")
        let mainFingerprint = "main|\(hour):\(minute)|\(weekdayList)"
        var planned: [PlannedAlarm] = [
            PlannedAlarm(
                id: alarmID,
                ownerID: alarmID,
                kind: .main,
                fingerprint: mainFingerprint,
                fireDate: slots.first?.fireDate,
                dayKey: slots.first?.dayKey
            )
        ]

        for slot in slots where !excludeBackupDayKeys.contains(slot.dayKey) {
            let dates = BackupPlanner.backupDates(after: slot.fireDate, now: now, lead: lead)
            for item in dates {
                let index = item.index
                let fire = item.fire
                let id = AlarmIdentity.backup(
                    alarmID: alarmID,
                    dayKey: slot.dayKey,
                    hour: hour,
                    minute: minute,
                    index: index
                )
                planned.append(
                    PlannedAlarm(
                        id: id,
                        ownerID: alarmID,
                        kind: .backup,
                        fingerprint: "backup|\(slot.dayKey)|\(hour):\(minute)|\(index)",
                        fireDate: fire,
                        dayKey: slot.dayKey,
                        ring: index
                    )
                )
            }
        }
        return planned
    }

    public static func capFixed(_ planned: [PlannedAlarm], limit: Int = BackupPlanner.maxFixedAlarms) -> (kept: [PlannedAlarm], dropped: Int) {
        let mains = planned.filter { $0.kind == .main }
        let fixed = planned.filter { $0.kind != .main }
        let ordered = fixed.sorted { ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
        if limit <= 0 {
            return (mains, ordered.count)
        }
        if ordered.count <= limit {
            return (mains + ordered, 0)
        }
        return (mains + Array(ordered.prefix(limit)), ordered.count - limit)
    }
}
