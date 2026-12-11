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
    /// The main alarm is one repeating (or one fixed) registration. A skipped morning
    /// (`SkipPlan`) takes its weekday out of the main alarm and adds a fixed ring 0 a week later.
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
        skipDayKey: String? = nil,
        lead: TimeInterval = 5
    ) -> [PlannedAlarm] {
        let skip = SkipPlan.shape(
            hour: hour,
            minute: minute,
            weekdays: weekdays,
            skipDayKey: skipDayKey,
            now: now,
            calendar: calendar
        )
        // A skipped morning has no chain. One more occurrence is read so the next mornings
        // still get theirs.
        let read = BackupPlanner.occurrences(
            hour: hour,
            minute: minute,
            weekdays: weekdays,
            now: now,
            calendar: calendar,
            horizonDays: horizonDays,
            maxOccurrences: maxOccurrences + (skip.skipped == nil ? 0 : 1)
        )
        .filter { $0.dayKey != skip.skipped?.dayKey }
        var slots = Array(read.prefix(max(maxOccurrences, 1)))
        // The resume morning may sit past the horizon (a once-a-week alarm). It still gets its
        // chain while there is room, so that one ring is not left on its own.
        if let resume = skip.resume, slots.count < max(maxOccurrences, 1),
           !slots.contains(where: { $0.dayKey == resume.dayKey }) {
            slots.append(resume)
        }
        var planned: [PlannedAlarm] = []
        // Every weekday skipped away (a once-a-week alarm): no repeating alarm until the resume ring.
        if !(skip.skipped != nil && skip.mainWeekdays.isEmpty) {
            let weekdayList = skip.mainWeekdays.sorted().map(String.init).joined(separator: ",")
            planned.append(
                PlannedAlarm(
                    id: alarmID,
                    ownerID: alarmID,
                    kind: .main,
                    fingerprint: "main|\(hour):\(minute)|\(weekdayList)",
                    fireDate: slots.first?.fireDate,
                    dayKey: slots.first?.dayKey
                )
            )
        }
        if let resume = skip.resume {
            planned.append(
                PlannedAlarm(
                    id: AlarmIdentity.backup(alarmID: alarmID, dayKey: resume.dayKey, hour: hour, minute: minute, index: 0),
                    ownerID: alarmID,
                    kind: .backup,
                    fingerprint: "backup|\(resume.dayKey)|\(hour):\(minute)|0",
                    fireDate: resume.fireDate,
                    dayKey: resume.dayKey,
                    ring: 0
                )
            )
        }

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
