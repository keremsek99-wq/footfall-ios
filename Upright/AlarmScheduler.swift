import AlarmKit
import AppIntents
import SwiftUI
import UprightCore

/// Runs when either system alarm button is tapped.
/// `openAppWhenRun` is deprecated in iOS 26. `supportedModes` asks for the app
/// before `perform` runs. The Stop button itself cannot be removed.
struct OpenMissionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Open Footfall"
    static var description = IntentDescription("Opens Footfall on the morning mission.")
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(title: "Alarm ID")
    var alarmID: String

    init() { alarmID = "" }
    init(alarmID: String) { self.alarmID = alarmID }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppStore.shared.activeMissionAlarmID = UUID(uuidString: alarmID)
        return .result()
    }
}

@MainActor
enum AlarmScheduler {
    typealias Configuration = AlarmManager.AlarmConfiguration<UprightMetadata>

    static let backupCount = BackupPlanner.backupCount
    static let backupSpacing: TimeInterval = BackupPlanner.spacing
    static let wakeCheckDelay: TimeInterval = WakeCheck.followUpDelay

    private static var manager: AlarmManager { AlarmManager.shared }

    static func requestAuthorization() async -> Bool {
        switch manager.authorizationState {
        case .authorized:
            return true
        case .denied:
            return false
        case .notDetermined:
            do { return try await manager.requestAuthorization() == .authorized }
            catch { return false }
        @unknown default:
            return false
        }
    }

    /// Re-creates what AlarmKit holds for this alarm. Does nothing until the user is subscribed.
    /// An alarm that is already ringing is left alone.
    static func sync(_ item: AlarmItem) async -> AlarmItem {
        guard AppStore.shared.isPro else { return item }
        var item = item
        guard item.enabled else {
            cancelAll(for: item)
            item.backupIDs = item.backupIDs.filter(isAlerting)
            if item.backupIDs.isEmpty { item.backupUntil = nil }
            return item
        }
        if !isAlerting(item.id) {
            try? manager.cancel(id: item.id)
            let days = item.weekdays.sorted().compactMap(localeWeekday)
            let repeats: Alarm.Schedule.Relative.Recurrence = days.isEmpty ? .never : .weekly(days)
            let time = Alarm.Schedule.Relative.Time(hour: item.hour, minute: item.minute)
            let schedule: Alarm.Schedule = .relative(Alarm.Schedule.Relative(time: time, repeats: repeats))
            await register(id: item.id, schedule: schedule, title: "Time to get up", missionID: item.id)
        }
        return await withBackups(item, after: .now)
    }

    /// Fixed backups for every occurrence inside the next week, not only tomorrow.
    /// Ids are stable, so a later sync updates the same alarms instead of leaking old ones.
    static func withBackups(_ item: AlarmItem, after date: Date) async -> AlarmItem {
        guard AppStore.shared.isPro else { return item }
        var item = item
        for id in item.backupIDs where !isAlerting(id) {
            try? manager.cancel(id: id)
        }
        let planned = ArmingPlan.make(
            alarmID: item.id,
            hour: item.hour,
            minute: item.minute,
            weekdays: item.weekdays,
            now: date,
            calendar: .current
        )
        let capped = ArmingPlan.capFixed(planned.filter { $0.kind == .backup })
        item.backupIDs = []
        item.backupUntil = nil
        for plan in capped.kept {
            guard let fire = plan.fireDate else { continue }
            if isAlerting(plan.id) {
                item.backupIDs.append(plan.id)
                item.backupUntil = fire
                continue
            }
            await register(
                id: plan.id,
                schedule: .fixed(fire),
                title: "Still in bed. Finish your mission.",
                missionID: item.id
            )
            item.backupIDs.append(plan.id)
            item.backupUntil = fire
        }
        return item
    }

    /// Extends the horizon when the furthest backup is inside two days.
    /// Opening the app does this. A background refresh may also call it, but iOS
    /// does not promise that refresh will run.
    static func rearmExpired(in store: AppStore) async {
        guard store.isPro else { return }
        let soon = Date.now.addingTimeInterval(2 * 24 * 60 * 60)
        for alarm in store.alarms where alarm.enabled {
            let needsTopUp = alarm.backupUntil.map { $0 < soon } ?? true
            guard needsTopUp, store.activeMissionAlarmID == nil else { continue }
            let updated = await withBackups(alarm, after: .now)
            if let index = store.alarms.firstIndex(where: { $0.id == updated.id }) {
                store.alarms[index] = updated
            }
        }
    }

    static func scheduleWakeCheck(for item: AlarmItem) async -> PendingWakeCheck? {
        guard AppStore.shared.isPro else { return nil }
        let id = AlarmIdentity.wake(alarmID: item.id, dayKey: DayKey.make(.now, calendar: .current))
        let when = Date.now.addingTimeInterval(wakeCheckDelay)
        await register(id: id, schedule: .fixed(when), title: "Wake check: are you still up?", missionID: item.id)
        return PendingWakeCheck(alarmID: id, fireDate: when)
    }

    private static func register(id: UUID, schedule: Alarm.Schedule, title: String, missionID: UUID) async {
        guard AppStore.shared.isPro else { return }
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            stopButton: AlarmButton(
                text: "Stop",
                textColor: Theme.dawnInk,
                systemImageName: "stop.circle"
            ),
            secondaryButton: AlarmButton(
                text: "Start mission",
                textColor: Theme.dawnInk,
                systemImageName: "figure.walk"
            ),
            secondaryButtonBehavior: .custom
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: UprightMetadata(),
            tintColor: Theme.sun
        )
        let intent = OpenMissionIntent(alarmID: missionID.uuidString)
        let configuration = Configuration.alarm(
            schedule: schedule,
            attributes: attributes,
            stopIntent: intent,
            secondaryIntent: intent,
            sound: .default
        )
        do { _ = try await manager.schedule(id: id, configuration: configuration) }
        catch { print("AlarmKit schedule failed: \(error)") }
    }

    static func cancelAll(for item: AlarmItem) {
        if !isAlerting(item.id) { try? manager.cancel(id: item.id) }
        item.backupIDs.forEach { id in
            guard !isAlerting(id) else { return }
            try? manager.cancel(id: id)
        }
    }

    static func cancel(id: UUID) {
        guard !isAlerting(id) else {
            try? manager.stop(id: id)
            return
        }
        try? manager.cancel(id: id)
    }

    /// Drops a scheduled alarm. A ringing alarm is left alone.
    static func cancelIfScheduled(_ id: UUID) {
        guard !isAlerting(id) else { return }
        try? manager.cancel(id: id)
    }

    /// Silence today's chain, then arm the rest of the horizon from after this morning.
    static func missionCompleted(for item: AlarmItem) async -> AlarmItem {
        var item = item
        if isAlerting(item.id) {
            try? manager.stop(id: item.id)
        }
        for id in item.backupIDs {
            if isAlerting(id) { try? manager.stop(id: id) }
            else { try? manager.cancel(id: id) }
        }
        item.backupIDs = []
        let horizon = Date.now.addingTimeInterval(Double(backupCount + 1) * backupSpacing)
        if item.weekdays.isEmpty {
            item.enabled = false
            item.backupUntil = nil
            return item
        }
        return await withBackups(item, after: horizon)
    }

    private static func isAlerting(_ id: UUID) -> Bool {
        // Reading the system list can throw. If it does, leave the alarm alone.
        guard let alarms = try? manager.alarms else { return true }
        return alarms.contains { $0.id == id && $0.state == .alerting }
    }

    private static func localeWeekday(_ calendarWeekday: Int) -> Locale.Weekday? {
        switch calendarWeekday {
        case 1: .sunday
        case 2: .monday
        case 3: .tuesday
        case 4: .wednesday
        case 5: .thursday
        case 6: .friday
        case 7: .saturday
        default: nil
        }
    }
}
