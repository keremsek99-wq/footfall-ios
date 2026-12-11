import ActivityKit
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
        // "Start mission" does not stop a ringing alarm on its own: AlarmKit leaves it alerting
        // until it is stopped. Silence it here; the backups still ring every few minutes
        // until the mission is finished.
        AlarmScheduler.silenceRinging()
        AppStore.shared.noteMissionOpened()
        AppStore.shared.activeMissionAlarmID = UUID(uuidString: alarmID)
        return .result()
    }
}

/// The Snooze button, on the first rings of an alarm that allows snoozing.
/// Runs without opening the app. See `AlarmScheduler.snooze()`.
struct SnoozeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Snooze"
    static var description = IntentDescription("Silences Footfall until the next ring.")
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Alarm ID")
    var alarmID: String

    init() { alarmID = "" }
    init(alarmID: String) { self.alarmID = alarmID }

    @MainActor
    func perform() async throws -> some IntentResult {
        if AlarmScheduler.snooze() {
            AppStore.shared.noteSnooze()
        }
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

    struct SyncResult {
        var item: AlarmItem
        var notice: ScheduleNotice
        /// False means the caller must keep the previously stored alarm.
        var persist: Bool
    }

    /// Where the alarm permission stands, for the onboarding permissions page.
    static var permission: AlarmManager.AuthorizationState { manager.authorizationState }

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

    /// Re-creates what AlarmKit holds for this alarm. An alarm that is off, or a second alarm
    /// without Pro, holds nothing. An alarm that is already ringing is left alone. A failed
    /// schedule does not cancel the previous chain and is not recorded as armed.
    static func sync(_ item: AlarmItem) async -> SyncResult {
        var item = item
        guard item.enabled, AppStore.shared.mayArm(item) else {
            cancelAll(for: item)
            item.backupIDs = item.backupIDs.filter(isAlerting)
            if item.backupIDs.isEmpty { item.backupUntil = nil }
            return SyncResult(item: item, notice: .none, persist: true)
        }
        if authorizationDenied {
            return SyncResult(item: item, notice: .permissionOff, persist: false)
        }
        if !isAlerting(item.id), !(await registerMain(item)) {
            if authorizationDenied {
                return SyncResult(item: item, notice: .permissionOff, persist: false)
            }
            guard holds(item.id) else {
                return SyncResult(item: item, notice: .didNotSchedule(keptPrevious: false), persist: false)
            }
            // An edit schedules the main alarm again under the id AlarmKit already holds.
            // If AlarmKit will not replace it in place, cancel it and schedule the edit.
            // If that fails too, put the saved version back, so a failed edit never
            // leaves the morning without its alarm.
            try? manager.cancel(id: item.id)
            if !(await registerMain(item)) {
                var restored = false
                if let previous = AppStore.shared.alarms.first(where: { $0.id == item.id }), previous.enabled {
                    restored = await registerMain(previous)
                }
                return SyncResult(item: item, notice: .didNotSchedule(keptPrevious: restored), persist: false)
            }
        }
        item = await withBackups(item, after: .now)
        return SyncResult(item: item, notice: .none, persist: true)
    }

    /// The repeating main alarm of a saved alarm: ring 0 of every morning. While a morning is
    /// skipped it repeats without that weekday (`SkipPlan`); a once-a-week alarm then holds no
    /// main alarm at all, and its next morning rings from the fixed resume alarm.
    private static func registerMain(_ item: AlarmItem) async -> Bool {
        let shape = SkipPlan.shape(
            hour: item.hour,
            minute: item.minute,
            weekdays: item.weekdays,
            skipDayKey: item.skipDay,
            now: .now,
            calendar: .current
        )
        if shape.skipped != nil && shape.mainWeekdays.isEmpty {
            if !isAlerting(item.id) { try? manager.cancel(id: item.id) }
            return true
        }
        let days = shape.mainWeekdays.sorted().compactMap(localeWeekday)
        let repeats: Alarm.Schedule.Relative.Recurrence = days.isEmpty ? .never : .weekly(days)
        let time = Alarm.Schedule.Relative.Time(hour: item.hour, minute: item.minute)
        let schedule: Alarm.Schedule = .relative(Alarm.Schedule.Relative(time: time, repeats: repeats))
        return await register(
            id: item.id, schedule: schedule, title: "Time to get up", missionID: item.id, tone: item.sound,
            snooze: SnoozeRule.offersSnooze(ring: 0, allowed: item.snoozes)
        )
    }

    // MARK: Test ring

    /// The one test alarm. Never part of a saved alarm, so it has its own fixed id.
    static let testRingID = UUID(uuidString: "6E0A4C1B-3F2D-4B8E-9A57-2C1D0E9F7A31")!
    static let testRingDelay: TimeInterval = 10
    /// While this is ahead, opening the app does not tidy the test alarm away.
    private static var testRingUntil: Date?

    /// A one-off alarm a few seconds from now with the chosen sound, so the person hears how
    /// Footfall rings through Silent and Focus before the first morning. Stop only: no mission,
    /// no backups, nothing recorded. Works without Pro.
    static func testRing(tone: AlarmTone) async -> Bool {
        guard await requestAuthorization() else { return false }
        try? manager.cancel(id: testRingID)
        let sound: AlertConfiguration.AlertSound
        if let file = tone.fileName {
            sound = .named(file)
        } else {
            sound = .default
        }
        let alert = AlarmPresentation.Alert(
            title: "Test alarm. This is how Footfall sounds in the morning.",
            stopButton: AlarmButton(text: "Stop", textColor: Theme.dawnInk, systemImageName: "stop.circle")
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: UprightMetadata(),
            tintColor: Theme.sun
        )
        let fire = Date.now.addingTimeInterval(testRingDelay)
        let configuration = Configuration.alarm(schedule: .fixed(fire), attributes: attributes, sound: sound)
        do {
            _ = try await manager.schedule(id: testRingID, configuration: configuration)
            testRingUntil = fire.addingTimeInterval(120)
            return true
        } catch {
            return false
        }
    }

    /// AlarmKit holds this id and it is not ringing.
    private static func holds(_ id: UUID) -> Bool {
        (try? manager.alarms)?.contains { $0.id == id && $0.state != .alerting } ?? false
    }

    /// Fixed backups for every occurrence inside the next week, not only tomorrow.
    /// Ids are stable, so a later sync updates the same alarms instead of leaking old ones.
    static func withBackups(_ item: AlarmItem, after date: Date) async -> AlarmItem {
        guard AppStore.shared.mayArm(item) else { return item }
        var item = item
        let planned = ArmingPlan.make(
            alarmID: item.id,
            hour: item.hour,
            minute: item.minute,
            weekdays: item.weekdays,
            now: date,
            calendar: .current,
            skipDayKey: item.skipDay
        )
        let capped = ArmingPlan.capFixed(planned.filter { $0.kind == .backup })
        var alerting: Set<UUID> = []
        for id in item.backupIDs where isAlerting(id) {
            alerting.insert(id)
        }
        var attempts: [BackupAttempt] = []
        for plan in capped.kept {
            guard let fire = plan.fireDate else { continue }
            if isAlerting(plan.id) {
                alerting.insert(plan.id)
                attempts.append(BackupAttempt(id: plan.id, fire: fire, alerting: true, scheduled: false))
                continue
            }
            var scheduled = await register(
                id: plan.id,
                schedule: .fixed(fire),
                title: plan.ring == 0 ? "Time to get up" : "Still in bed. Finish your mission.",
                missionID: item.id,
                tone: item.sound,
                snooze: SnoozeRule.offersSnooze(ring: plan.ring, allowed: item.snoozes)
            )
            if !scheduled, holds(plan.id) {
                // A backup id names its morning, time and place in the chain, so the alarm
                // AlarmKit already holds under it rings at this very time. Keep it rather than
                // leave a gap; only a sound or snooze change is lost.
                scheduled = true
            }
            attempts.append(BackupAttempt(id: plan.id, fire: fire, alerting: false, scheduled: scheduled))
        }
        let merged = BackupArmingPlan.merge(
            previous: item.backupIDs,
            previousUntil: item.backupUntil,
            desired: attempts,
            alerting: alerting
        )
        for id in merged.cancel where !isAlerting(id) {
            try? manager.cancel(id: id)
        }
        item.backupIDs = merged.ids
        item.backupUntil = merged.until
        return item
    }

    /// Arms backups the plan wants beyond the last one armed.
    /// Opening the app does this. A background refresh may also call it, but iOS
    /// does not promise that refresh will run. A chain that is ringing or about
    /// to ring is left alone, so opening the app is not a way to drop it.
    static func rearmExpired(in store: AppStore) async {
        if authorizationDenied {
            store.scheduleNotice = .permissionOff
            return
        }
        await reconcileLive(in: store)
        // A skipped morning that has gone by: the plan above already holds the whole week
        // again, so the stored key can go.
        for index in store.alarms.indices where store.alarms[index].skipDay != nil {
            if store.alarms[index].skipped() == nil { store.alarms[index].skipDay = nil }
        }
        for alarm in store.alarms where store.isArmable(alarm) {
            guard store.activeMissionAlarmID == nil, !chainPending(alarm) else { continue }
            let wanted = ArmingPlan.make(
                alarmID: alarm.id,
                hour: alarm.hour,
                minute: alarm.minute,
                weekdays: alarm.weekdays,
                now: .now,
                calendar: .current,
                skipDayKey: alarm.skipDay
            )
            .filter { $0.kind == .backup }
            .compactMap(\.fireDate)
            .max()
            guard BackupCoverage.needsTopUp(backupUntil: alarm.backupUntil, wanted: wanted) else { continue }
            let updated = await withBackups(alarm, after: .now)
            if let index = store.alarms.firstIndex(where: { $0.id == updated.id }) {
                store.alarms[index] = updated
            }
        }
    }

    /// True while this alarm is ringing or one of its backups is due inside the chain length.
    /// If the system list cannot be read, assume a chain is pending and change nothing.
    private static func chainPending(_ item: AlarmItem) -> Bool {
        guard let live = try? manager.alarms else { return true }
        let now = Date.now
        let end = now.addingTimeInterval(Double(backupCount) * backupSpacing)
        let backups = Set(item.backupIDs)
        return live.contains { alarm in
            guard alarm.id == item.id || backups.contains(alarm.id) else { return false }
            if alarm.state == .alerting { return true }
            guard backups.contains(alarm.id) else { return false }
            switch alarm.schedule {
            case .fixed(let date):
                return date > now && date <= end
            default:
                return false
            }
        }
    }

    /// The alarm whose mission is owed right now: it is ringing, or it rang and
    /// its backups are still waiting. Nil when the system list cannot be read.
    static func owedMission(in store: AppStore) -> UUID? {
        guard let live = try? manager.alarms else { return nil }
        var fixed: [UUID: Date] = [:]
        var alerting = Set<UUID>()
        for alarm in live {
            if alarm.state == .alerting { alerting.insert(alarm.id) }
            switch alarm.schedule {
            case .fixed(let date):
                fixed[alarm.id] = date
            default:
                break
            }
        }
        let now = Date.now
        let chain = Double(backupCount) * backupSpacing
        for item in store.alarms where item.enabled {
            if alerting.contains(item.id) || item.backupIDs.contains(where: alerting.contains) {
                return item.id
            }
            let fire = MorningDebt.lastFire(
                hour: item.hour,
                minute: item.minute,
                weekdays: item.weekdays,
                now: now,
                calendar: .current
            )
            let pending = item.backupIDs.compactMap { fixed[$0] }
            if MorningDebt.isOwed(lastFire: fire, pendingBackups: pending, now: now, chain: chain) {
                return item.id
            }
        }
        return nil
    }

    static func scheduleWakeCheck(for item: AlarmItem) async -> PendingWakeCheck? {
        guard AppStore.shared.mayArm(item) else { return nil }
        let id = AlarmIdentity.wake(alarmID: item.id, dayKey: DayKey.make(.now, calendar: .current))
        let when = Date.now.addingTimeInterval(wakeCheckDelay)
        let scheduled = await register(
            id: id, schedule: .fixed(when), title: "Wake check: are you still up?", missionID: item.id, tone: item.sound
        )
        guard scheduled else { return nil }
        return PendingWakeCheck(alarmID: id, fireDate: when, parentID: item.id)
    }

    /// Cancels a quiet wake-check alarm while the plan is off, and keeps a still-future record.
    /// A ringing alarm is left alone. An empty entitlement scan still comes through here.
    static func retainWakeCheck(_ check: PendingWakeCheck?) -> PendingWakeCheck? {
        let held = check.map { HeldWakeCheck(alarmID: $0.alarmID, fireDate: $0.fireDate) }
        let ringing = held.map { isAlerting($0.alarmID) } ?? false
        let decision = WakeCheckRetention.revoke(held: held, now: .now, ringing: ringing)
        if decision.cancelQuietAlarm, let id = held?.alarmID {
            cancelIfScheduled(id)
        }
        return decision.kept.map { PendingWakeCheck(alarmID: $0.alarmID, fireDate: $0.fireDate, parentID: check?.parentID) }
    }

    /// Puts a held wake check back when Pro is true and the fire time is still ahead.
    /// The record stays even if scheduling fails, so the Home card is not lost.
    static func restoreHeldWakeCheck(_ check: PendingWakeCheck?, alarmIDs: [UUID]) async -> PendingWakeCheck? {
        let held = check.map { HeldWakeCheck(alarmID: $0.alarmID, fireDate: $0.fireDate) }
        let ringing = held.map { isAlerting($0.alarmID) } ?? false
        switch WakeCheckRetention.restore(held: held, now: .now, ringing: ringing) {
        case .clear:
            return nil
        case .leaveRinging(let kept):
            return PendingWakeCheck(alarmID: kept.alarmID, fireDate: kept.fireDate, parentID: check?.parentID)
        case .reschedule(let kept):
            let record = PendingWakeCheck(alarmID: kept.alarmID, fireDate: kept.fireDate, parentID: check?.parentID)
            let scheduledAt = kept.fireDate.addingTimeInterval(-wakeCheckDelay)
            guard let missionID = WakeCheckLink.parentID(
                wakeID: kept.alarmID,
                alarmIDs: alarmIDs,
                scheduledAt: scheduledAt,
                calendar: .current
            ) else {
                return record
            }
            guard !isAlerting(kept.alarmID) else { return record }
            _ = await register(
                id: kept.alarmID,
                schedule: .fixed(kept.fireDate),
                title: "Wake check: are you still up?",
                missionID: missionID
            )
            return record
        }
    }

    static func noteAuthorization(in store: AppStore) {
        if authorizationDenied {
            store.scheduleNotice = .permissionOff
        } else if store.scheduleNotice == .permissionOff {
            store.scheduleNotice = .none
        }
    }

    private static var authorizationDenied: Bool {
        if case .denied = manager.authorizationState { return true }
        return false
    }

    /// `tone` nil means the saved alarm's tone, looked up by `missionID`.
    /// `snooze` swaps "Start mission" for "Snooze". Stop still opens the mission.
    private static func register(
        id: UUID,
        schedule: Alarm.Schedule,
        title: LocalizedStringResource,
        missionID: UUID,
        tone: AlarmTone? = nil,
        snooze: Bool = false
    ) async -> Bool {
        // Callers decide which alarms ring; this only refuses an alarm paused without Pro.
        guard !AppStore.shared.pausedAlarmIDs.contains(missionID) else { return false }
        let chosen = tone ?? AppStore.shared.alarms.first { $0.id == missionID }?.sound ?? .standard
        let sound: AlertConfiguration.AlertSound
        if let file = chosen.fileName {
            sound = .named(file)
        } else {
            sound = .default
        }
        let alert = AlarmPresentation.Alert(
            title: title,
            stopButton: AlarmButton(
                text: "Stop",
                textColor: Theme.dawnInk,
                systemImageName: "stop.circle"
            ),
            secondaryButton: snooze
                ? AlarmButton(text: "Snooze", textColor: Theme.dawnInk, systemImageName: "zzz")
                : AlarmButton(text: "Start mission", textColor: Theme.dawnInk, systemImageName: "figure.walk"),
            secondaryButtonBehavior: .custom
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: UprightMetadata(),
            tintColor: Theme.sun
        )
        let intent = OpenMissionIntent(alarmID: missionID.uuidString)
        let secondary: any LiveActivityIntent
        if snooze {
            secondary = SnoozeIntent(alarmID: missionID.uuidString)
        } else {
            secondary = intent
        }
        let configuration = Configuration.alarm(
            schedule: schedule,
            attributes: attributes,
            stopIntent: intent,
            secondaryIntent: secondary,
            sound: sound
        )
        do {
            _ = try await manager.schedule(id: id, configuration: configuration)
            return true
        } catch {
            return false
        }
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

    /// The Snooze button. Silences what is ringing only when another ring is already
    /// set within a few minutes (`SnoozeRule.window`); otherwise it keeps ringing, so a
    /// snooze cannot end the morning. Schedules nothing. True when it silenced.
    static func snooze() -> Bool {
        guard let live = try? manager.alarms else { return false }
        let upcoming = live.compactMap { alarm -> Date? in
            guard alarm.state != .alerting else { return nil }
            switch alarm.schedule {
            case .fixed(let date):
                return date
            default:
                return nil
            }
        }
        guard SnoozeRule.maySilence(now: .now, scheduledRings: upcoming) else { return false }
        silenceRinging()
        return true
    }

    /// Stops every alarm of the app that is ringing now. Scheduled backups are kept.
    static func silenceRinging() {
        guard let live = try? manager.alarms else { return }
        for alarm in live where alarm.state == .alerting {
            try? manager.stop(id: alarm.id)
        }
    }

    /// When this alarm's next backup rings if the mission is not finished. Nil when none is waiting.
    static func nextRing(for item: AlarmItem) -> Date? {
        guard let live = try? manager.alarms else { return nil }
        let backups = Set(item.backupIDs)
        let now = Date.now
        return live.compactMap { alarm -> Date? in
            guard backups.contains(alarm.id), alarm.state == .scheduled else { return nil }
            if case .fixed(let date) = alarm.schedule, date > now { return date }
            return nil
        }
        .min()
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
        if item.skipDay != nil && item.skipped() == nil {
            // The skipped morning is behind us (this may be its resume ring): the main alarm
            // repeats on every one of its days again.
            item.skipDay = nil
            _ = await replaceMain(item)
        }
        return await withBackups(item, after: horizon)
    }

    /// Registers the main alarm again under its id. If AlarmKit will not replace it in place,
    /// cancels it and registers again.
    private static func replaceMain(_ item: AlarmItem) async -> Bool {
        if await registerMain(item) { return true }
        guard holds(item.id) else { return false }
        try? manager.cancel(id: item.id)
        return await registerMain(item)
    }

    /// Compares AlarmKit's id and schedule with the stored plan. A missing or
    /// changed alarm is scheduled again. A ringing alarm is not cancelled.
    /// The two-day horizon top-up below is unchanged.
    private static func reconcileLive(in store: AppStore) async {
        guard store.activeMissionAlarmID == nil else { return }
        guard let live = try? manager.alarms else { return }
        let plans = desiredPlans(in: store)
        let desired = plans.map { DesiredAlarm(id: $0.id, fingerprint: $0.fingerprint) }
        let liveModels = live.map { alarm in
            LiveAlarm(
                id: alarm.id,
                fingerprint: ScheduleMatch.fingerprint(id: alarm.id, shape: shape(of: alarm), desired: plans),
                isAlerting: alarm.state == .alerting
            )
        }
        let actions = AlarmReconciler.plan(desired: desired, live: liveModels)
        let liveIDs = Set(live.map(\.id))
        let needed = Set(actions.filter { $0.kind == .schedule }.map(\.id))
        var scheduled = Set<UUID>()
        var failed = false
        var keptPrevious = false
        for action in actions where action.kind == .schedule {
            guard let plan = plans.first(where: { $0.id == action.id }) else { continue }
            if await register(plan, in: store) {
                scheduled.insert(plan.id)
            } else {
                failed = true
                if liveIDs.contains(plan.id) { keptPrevious = true }
            }
        }
        let protected = Set(store.alarms.flatMap(\.backupIDs))
        let testing = testRingUntil.map { $0 > .now } ?? false
        let cancel = BackupChainGuard.cancellable(
            proposed: actions.filter { $0.kind == .cancel }.map(\.id),
            protected: protected,
            needed: needed,
            scheduled: scheduled
        )
        for id in cancel where !isAlerting(id) {
            // A test ring of the last two minutes is not a leftover.
            if testing && id == testRingID { continue }
            try? manager.cancel(id: id)
        }
        if failed && store.scheduleNotice != .permissionOff {
            store.scheduleNotice = .didNotSchedule(keptPrevious: keptPrevious)
        }
    }

    private static func desiredPlans(in store: AppStore) -> [PlannedAlarm] {
        var plans: [PlannedAlarm] = []
        let now = Date.now
        let calendar = Calendar.current
        for alarm in store.alarms where store.isArmable(alarm) {
            let made = ArmingPlan.make(
                alarmID: alarm.id,
                hour: alarm.hour,
                minute: alarm.minute,
                weekdays: alarm.weekdays,
                now: now,
                calendar: calendar,
                skipDayKey: alarm.skipDay
            )
            plans.append(contentsOf: ArmingPlan.capFixed(made).kept)
        }
        if let wake = store.wakeCheck {
            let parent = wakeParent(wake, in: store)
            plans.append(PlannedAlarm(
                id: wake.alarmID,
                ownerID: parent ?? wake.alarmID,
                kind: .wake,
                fingerprint: "wake|\(wake.alarmID.uuidString.lowercased())",
                fireDate: wake.fireDate,
                dayKey: nil
            ))
        }
        return plans
    }

    private static func wakeParent(_ wake: PendingWakeCheck, in store: AppStore) -> UUID? {
        let calendar = Calendar.current
        let moments = [wake.fireDate, wake.fireDate.addingTimeInterval(-WakeCheck.followUpDelay)]
        let keys = Set(moments.map { DayKey.make($0, calendar: calendar) })
        return store.alarms.map(\.id).first { id in
            keys.contains { AlarmIdentity.wake(alarmID: id, dayKey: $0) == wake.alarmID }
        }
    }

    private static func register(_ plan: PlannedAlarm, in store: AppStore) async -> Bool {
        switch plan.kind {
        case .wake:
            guard plan.ownerID != plan.id, let fire = plan.fireDate else { return false }
            return await register(id: plan.id, schedule: .fixed(fire), title: "Wake check: are you still up?", missionID: plan.ownerID)
        case .main:
            guard let item = store.alarms.first(where: { $0.id == plan.ownerID }) else { return false }
            return await registerMain(item)
        case .backup:
            guard let fire = plan.fireDate else { return false }
            let allowed = store.alarms.first { $0.id == plan.ownerID }?.snoozes
            return await register(
                id: plan.id, schedule: .fixed(fire),
                title: plan.ring == 0 ? "Time to get up" : "Still in bed. Finish your mission.",
                missionID: plan.ownerID,
                snooze: SnoozeRule.offersSnooze(ring: plan.ring, allowed: allowed)
            )
        }
    }

    private static func shape(of alarm: Alarm) -> AlarmScheduleShape? {
        switch alarm.schedule {
        case .fixed(let date):
            return .fixed(date)
        case .relative(let relative):
            let weekdays: Set<Int>
            switch relative.repeats {
            case .never:
                weekdays = []
            case .weekly(let days):
                weekdays = Set(days.compactMap(calendarWeekday))
            @unknown default:
                return nil
            }
            return .relative(hour: relative.time.hour, minute: relative.time.minute, weekdays: weekdays)
        case nil:
            return nil
        @unknown default:
            return nil
        }
    }

    private static func calendarWeekday(_ day: Locale.Weekday) -> Int? {
        switch day {
        case .sunday: 1
        case .monday: 2
        case .tuesday: 3
        case .wednesday: 4
        case .thursday: 5
        case .friday: 6
        case .saturday: 7
        @unknown default: nil
        }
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
