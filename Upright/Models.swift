import Foundation
import Observation
import UprightCore
import WidgetKit

enum MissionKind: String, Codable, CaseIterable, Identifiable {
    case anchor   // scan a barcode or tap an NFC tag that lives away from the bed
    case steps    // walk a fixed number of steps
    case light    // make the room bright: main light on or curtains open
    case photo    // photograph a saved spot away from the bed
    case math     // solve three sums

    /// Offered during onboarding. The spot photo needs a setup shot and is added from the alarm editor.
    static let starter: [MissionKind] = [.steps, .light, .anchor, .math]
    /// The alarm editor's mission page: the onboarding order, with the spot photo before sums.
    static let editorOrder: [MissionKind] = [.steps, .light, .anchor, .photo, .math]

    var id: String { rawValue }
    var title: String {
        switch self {
        case .anchor: return String(localized: "Anchor scan")
        case .steps: return String(localized: "Walk it off")
        case .light: return String(localized: "Lights on")
        case .photo: return String(localized: "Spot photo")
        case .math: return String(localized: "Math")
        }
    }
    var detail: String {
        switch self {
        case .anchor: return String(localized: "Walk to your anchor, a barcode (toothpaste, coffee jar) or an NFC sticker, and scan it.")
        case .steps: return String(localized: "Walk \(StepMission.morningTarget) steps. Nothing to set up.")
        case .light: return String(localized: "Turn on the main light or open the curtains. Light is one of the best-studied ways to shake off grogginess. Nothing to set up.")
        case .photo: return String(localized: "Photograph the same spot you saved, such as the bathroom sink.")
        case .math: return String(localized: "Solve three sums. Works anywhere, weaker than the others.")
        }
    }
    var symbol: String {
        switch self {
        case .anchor: return "barcode.viewfinder"
        case .steps: return "figure.walk"
        case .light: return "sun.max"
        case .photo: return "camera.viewfinder"
        case .math: return "plus.forwardslash.minus"
        }
    }
}

/// Every Footfall tone starts quieter and gets louder. `system` is the standard alarm sound.
enum AlarmTone: String, Codable, CaseIterable, Identifiable {
    case pulse, sunrise, chime, siren, drum, system

    /// New alarms use this one.
    /// New alarms use this one. Melodic alarm sounds are linked to less morning grogginess
    /// (McFarlane et al., PLOS ONE 2020; Clocks & Sleep 2020).
    static let standard: AlarmTone = .sunrise
    /// What an alarm saved without a tone played before Sunrise became the default.
    static let earlierStandard: AlarmTone = .pulse

    var id: String { rawValue }
    var title: String {
        switch self {
        case .pulse: return String(localized: "Pulse")
        case .sunrise: return String(localized: "Sunrise")
        case .chime: return String(localized: "Chime")
        case .siren: return String(localized: "Siren")
        case .drum: return String(localized: "Drum")
        case .system: return String(localized: "iPhone default")
        }
    }
    var detail: String {
        switch self {
        case .pulse: return String(localized: "Short beeps in fours")
        case .sunrise: return String(localized: "A soft melody that speeds up. Recommended: melodic alarms are linked to less grogginess")
        case .chime: return String(localized: "Bells with a gentle start")
        case .siren: return String(localized: "Two tones, loud early. For sleeping through alarms")
        case .drum: return String(localized: "A low beat that carries through sleep")
        case .system: return String(localized: "The standard alarm sound")
        }
    }
    /// Bundled file name, or nil for the system sound. Names match `ToneFiles.names`.
    var fileName: String? { self == .system ? nil : ToneFiles.file(rawValue) }
}

struct AlarmItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var hour = 7
    var minute = 0
    /// Calendar weekday numbers, 1 = Sunday ... 7 = Saturday. Empty = one-off.
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    var mission: MissionKind = .steps
    var wakeCheck = true
    var enabled = true
    /// Optional so alarms saved before sounds existed still load.
    var tone: AlarmTone?
    /// Fixed alarms that re-ring after the main one until the mission is done.
    var backupIDs: [UUID] = []
    /// Fire date of the last armed backup. When this is in the past the chain must be re-armed.
    var backupUntil: Date?
    /// Snoozes allowed per morning, 0 to 2. Optional so alarms saved before snooze still load (as 0).
    var snoozes: Int?
    /// The person's own name for it ("Gym"). Optional so alarms saved before labels still load.
    var label: String?
    /// One morning that stays quiet, as a day key ("2026-12-25"). See `SkipPlan`. Optional so
    /// alarms saved before skipping existed still load. Ignored once that morning's time has passed.
    var skipDay: String?
    /// When the time and days were last set, or the alarm last turned on. A ring before this
    /// never happened, so it cannot be a missed morning. Optional: alarms from 1.0 load as nil.
    var ringsSince: Date?

    var timeText: String { String(format: "%02d:%02d", hour, minute) }
    var sound: AlarmTone { tone ?? .standard }
    var snoozeLimit: Int { SnoozeRule.clamped(snoozes) }

    /// Next date this alarm fires, strictly after `date`. A skipped morning is passed over.
    func nextFire(after date: Date = .now) -> Date? {
        NextRing.after(date, hour: hour, minute: minute, weekdays: weekdays, skipDay: skipDay, calendar: .current)
    }

    /// The skipped morning, while it is still ahead.
    func skipped(at date: Date = .now) -> FireSlot? {
        SkipPlan.skippedFire(dayKey: skipDay, hour: hour, minute: minute, weekdays: weekdays, now: date, calendar: .current)
    }

    /// The morning "Skip" would silence now. Nil for a one-off alarm or while a morning is already skipped.
    func skippable(at date: Date = .now) -> FireSlot? {
        guard skipped(at: date) == nil else { return nil }
        return SkipPlan.nextSkippable(hour: hour, minute: minute, weekdays: weekdays, now: date, calendar: .current)
    }

    /// Same time and days as `other`. A skip only stays with the alarm it was made for.
    func ringsLike(_ other: AlarmItem) -> Bool {
        hour == other.hour && minute == other.minute && weekdays == other.weekdays
    }
}

/// Answers from the onboarding quiz. Used to personalise the plan and the paywall copy.
struct UserProfile: Codable, Equatable {
    var goal = ""
    var snoozesPerMorning = 0
    var failureMode = ""
    /// Minutes from the alarm to out of bed, from the onboarding answer. Optional so older saves still load.
    var minutesToUp: Int?
    /// Target time to floor, in seconds.
    var targetSeconds: Int?

    /// Estimate built only from the user's own answer and a 9-minute snooze.
    var snoozeHoursPerYear: Int { SnoozeMath.hoursPerYear(snoozesPerMorning: snoozesPerMorning) }
}

struct PendingWakeCheck: Codable, Equatable {
    var alarmID: UUID      // AlarmKit id of the wake-check alarm
    var fireDate: Date
    /// The saved alarm this check follows. Its mission decides the proof asked for.
    var parentID: UUID?
}

/// Session-only. Not stored. Home and the editor read it after a schedule attempt.
enum ScheduleNotice: Equatable {
    case none
    case permissionOff
    case didNotSchedule(keptPrevious: Bool)

    var text: String? {
        switch self {
        case .none:
            return nil
        case .permissionOff:
            return String(localized: "Alarm permission is off. Enable it in Settings.")
        case .didNotSchedule(true):
            return String(localized: "That did not schedule. Your previous alarm is still set.")
        case .didNotSchedule(false):
            return String(localized: "That did not schedule.")
        }
    }
}

@Observable
final class AppStore {
    static let shared = AppStore()

    var alarms: [AlarmItem] = [] {
        didSet {
            // Assigned once, outside the loop. Whether or not this assignment runs didSet
            // again, the second pass finds nothing to stamp.
            if let stamped = stampedRingsSince(old: oldValue) { alarms = stamped }
            save()
        }
    }

    /// The alarms with `ringsSince` set on any that are new, moved to another time or day,
    /// or turned back on. Nil when nothing needs a stamp.
    private func stampedRingsSince(old: [AlarmItem]) -> [AlarmItem]? {
        guard !loading else { return nil }
        let now = Date.now
        var result = alarms
        var changed = false
        for index in result.indices {
            let item = result[index]
            if let before = old.first(where: { $0.id == item.id }) {
                guard !before.ringsLike(item) || (!before.enabled && item.enabled),
                      item.ringsSince == before.ringsSince else { continue }
            } else if item.ringsSince != nil {
                continue
            }
            result[index].ringsSince = now
            changed = true
        }
        return changed ? result : nil
    }

    /// Today's ring that Yorgan won: the whole backup chain rang and no mission was finished.
    func missedMorning(now: Date = .now) -> (alarm: AlarmItem, fire: Date)? {
        let chain = Double(BackupPlanner.backupCount) * BackupPlanner.spacing
        return alarms.lazy.filter(\.enabled).compactMap { item -> (alarm: AlarmItem, fire: Date)? in
            MissedMorning.fire(hour: item.hour, minute: item.minute, weekdays: item.weekdays,
                               skipDayKey: item.skipDay, ringsSince: item.ringsSince,
                               lastWin: self.lastSuccess, now: now, chain: chain, calendar: .current)
                .map { (alarm: item, fire: $0) }
        }.max { $0.fire < $1.fire }
    }
    var anchorCode: String? { didSet { save() } }
    var onboarded = false { didSet { save() } }
    var isPro = false { didSet { save() } }
    /// Picked the free alarm on the paywall after onboarding. That paywall is not shown again.
    var choseFree = false { didSet { save() } }
    var streak = 0 { didSet { save() } }
    var lastSuccess: Date? { didSet { save() } }
    var wakeCheck: PendingWakeCheck? { didSet { save() } }
    /// Time from the alarm to the finished mission, one entry per morning.
    var floorTimes: [FloorTime] = [] { didSet { save() } }
    /// Won mornings, all time. Each one finds a thing in Lost and found.
    var wins = 0 { didSet { save() } }
    /// How Yorgan talks during missions.
    var attitude: Attitude = .cheeky { didSet { save() } }
    var profile = UserProfile() { didSet { save() } }
    var reviewRequested = false { didSet { save() } }
    /// "First minutes" after the mission. Steps are stored as typed; `routine` fills blanks with defaults.
    var routineOn = true { didSet { save() } }
    /// Empty entries mean the suggestion, shown in the phone's language.
    var routineSteps: [String] = ["", "", ""] { didSet { save() } }
    var routineDays: [RoutineDay] = [] { didSet { save() } }
    /// Night test (spec phase 0): the tester's records, and when the alarm opened the mission.
    var nightRecords: [NightRecord] = [] { didSet { save() } }
    var missionOpenings: [Date] = [] { didSet { save() } }
    /// Snoozes per morning, keyed by day. Written by the Snooze button.
    var snoozeLog: [String: Int] = [:] { didSet { save() } }
    /// Day keys of mornings skipped on purpose, so they do not break the streak. The last 30.
    var skippedMornings: [String] = [] { didSet { save() } }
    /// Not saved: set again by the next schedule attempt. The widgets show it until then.
    var scheduleNotice: ScheduleNotice = .none { didSet { publishBoard() } }

    /// Set by the App Intent when the alarm alert opens the app.
    /// Stored, so force-quitting the app does not end the mission.
    var activeMissionAlarmID: UUID? {
        didSet {
            guard !loading else { return }
            if activeMissionAlarmID == nil {
                activeMissionSince = nil
            } else if activeMissionSince == nil || oldValue != activeMissionAlarmID {
                activeMissionSince = .now
            }
            save()
        }
    }
    /// When the unfinished mission was opened. See `MissionHold`.
    private(set) var activeMissionSince: Date?

    private struct Snapshot: Codable {
        var alarms: [AlarmItem]
        var anchorCode: String?
        var onboarded: Bool
        var isPro: Bool
        var choseFree: Bool?
        var streak: Int
        var lastSuccess: Date?
        var wakeCheck: PendingWakeCheck?
        var profile: UserProfile?
        var reviewRequested: Bool?
        var floorTimes: [FloorTime]?
        var wins: Int?
        var attitude: String?
        var routineOn: Bool?
        var routineSteps: [String]?
        var routineDays: [RoutineDay]?
        var nightRecords: [NightRecord]?
        var missionOpenings: [Date]?
        var snoozeLog: [String: Int]?
        var skippedMornings: [String]?
        var activeMissionAlarmID: UUID?
        var activeMissionSince: Date?
    }

    @ObservationIgnored private let key = "upright.store.v1"
    @ObservationIgnored private var loading = false

    /// The last board the widgets were given.
    @ObservationIgnored private var publishedBoard: AlarmBoard?

    private init() {
        load()
        publishBoard()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let s = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        loading = true
        // Alarms saved without a tone keep the sound they had; only new alarms start on the new default.
        alarms = s.alarms.map { alarm in
            var alarm = alarm
            if alarm.tone == nil { alarm.tone = AlarmTone.earlierStandard }
            return alarm
        }
        anchorCode = s.anchorCode
        onboarded = s.onboarded
        isPro = s.isPro
        choseFree = s.choseFree ?? false
        streak = s.streak
        lastSuccess = s.lastSuccess
        wakeCheck = s.wakeCheck
        profile = s.profile ?? UserProfile()
        reviewRequested = s.reviewRequested ?? false
        floorTimes = Array((s.floorTimes ?? []).suffix(FloorTimes.kept))
        wins = s.wins ?? LostAndFound.startingWins(recordedMornings: floorTimes.count, streak: s.streak)
        attitude = s.attitude.flatMap(Attitude.init(rawValue:)) ?? .cheeky
        routineOn = s.routineOn ?? true
        routineSteps = Routine.stored(s.routineSteps ?? ["", "", ""])
        routineDays = Array((s.routineDays ?? []).suffix(Routine.kept))
        nightRecords = s.nightRecords ?? []
        missionOpenings = s.missionOpenings ?? []
        snoozeLog = s.snoozeLog ?? [:]
        skippedMornings = s.skippedMornings ?? []
        if MissionHold.isLive(startedAt: s.activeMissionSince, now: .now) {
            activeMissionSince = s.activeMissionSince
            activeMissionAlarmID = s.activeMissionAlarmID
        }
        loading = false
    }

    private func save() {
        guard !loading else { return }
        let s = Snapshot(alarms: alarms, anchorCode: anchorCode, onboarded: onboarded,
                         isPro: isPro, choseFree: choseFree, streak: streak, lastSuccess: lastSuccess, wakeCheck: wakeCheck,
                         profile: profile, reviewRequested: reviewRequested, floorTimes: floorTimes, wins: wins, attitude: attitude.rawValue,
                         routineOn: routineOn, routineSteps: routineSteps, routineDays: routineDays,
                         nightRecords: nightRecords, missionOpenings: missionOpenings, snoozeLog: snoozeLog,
                         skippedMornings: skippedMornings, activeMissionAlarmID: activeMissionAlarmID, activeMissionSince: activeMissionSince)
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: key)
        }
        publishBoard()
    }

    /// What the next-alarm widget shows. Same inputs as the ready line on Home.
    var widgetBoard: AlarmBoard {
        AlarmBoard(
            alarms: alarms.filter(isArmable).map {
                AlarmBoard.Alarm(hour: $0.hour, minute: $0.minute, weekdays: $0.weekdays, backupUntil: $0.backupUntil, skipDay: $0.skipDay)
            },
            blocked: scheduleNotice != .none
        )
    }

    /// Hands the widgets a new board when it changed. Reads nothing from AlarmKit and schedules nothing.
    private func publishBoard() {
        guard !loading else { return }
        let board = widgetBoard
        guard board != publishedBoard, SharedBoard.write(board) else { return }
        publishedBoard = board
        WidgetCenter.shared.reloadTimelines(ofKind: SharedBoard.widgetKind)
    }

    func alarm(for id: UUID?) -> AlarmItem? {
        guard let id else { return nil }
        return alarms.first { $0.id == id || $0.backupIDs.contains(id) }
    }

    // MARK: Free tier (see FreeTier). With Pro every answer below is the same as `enabled`.

    private func slots(with edit: AlarmItem? = nil) -> [FreeTier.Slot] {
        var list = alarms
        if let edit {
            if let index = list.firstIndex(where: { $0.id == edit.id }) {
                list[index] = edit
            } else {
                list.append(edit)
            }
        }
        return list.map { FreeTier.Slot(id: $0.id, enabled: $0.enabled) }
    }

    /// May AlarmKit hold this alarm, counting the edit in hand? Always with Pro.
    func mayArm(_ item: AlarmItem) -> Bool {
        FreeTier.mayArm(item.id, isPro: isPro, alarms: slots(with: item))
    }

    /// On, and allowed to ring.
    func isArmable(_ item: AlarmItem) -> Bool {
        item.enabled && mayArm(item)
    }

    /// On but silent until Pro. Only after a plan ends with several alarms on.
    var pausedAlarmIDs: Set<UUID> {
        FreeTier.paused(slots(), isPro: isPro)
    }

    func mayEnable(_ item: AlarmItem) -> Bool {
        FreeTier.mayEnable(item.id, isPro: isPro, alarms: slots())
    }

    var mayAddAlarm: Bool {
        FreeTier.mayAdd(existing: alarms.count, isPro: isPro)
    }

    var nextAlarm: (item: AlarmItem, date: Date)? {
        alarms.filter(isArmable)
            .compactMap { a in a.nextFire().map { (a, $0) } }
            .min { $0.1 < $1.1 }
            .map { (item: $0.0, date: $0.1) }
    }

    /// Drops a mission that was opened and never finished once it is stale.
    func releaseStaleMission(now: Date = .now) {
        // No start time means the mission is finished and the dawn screen is showing.
        guard activeMissionAlarmID != nil, let since = activeMissionSince else { return }
        if !MissionHold.isLive(startedAt: since, now: now) {
            activeMissionAlarmID = nil
        }
    }

    /// The mission is done. The dawn screen may still be showing, but a relaunch must not bring the mission back.
    func settleMission() {
        activeMissionSince = nil
        save()
    }

    func recordSuccess() {
        let cal = Calendar.current
        if let last = lastSuccess, cal.isDateInToday(last) { return }
        wins += 1
        // Mornings with no alarm set (a weekend on a weekday alarm) do not break the streak.
        let scheduled = alarms.filter(\.enabled).reduce(into: Set<Int>()) { $0.formUnion($1.weekdays) }
        streak = MorningStreak.next(
            current: streak,
            lastSuccess: lastSuccess,
            now: .now,
            scheduledWeekdays: scheduled,
            calendar: cal,
            skippedDayKeys: Set(skippedMornings)
        )
        lastSuccess = .now
    }

    var routine: [String] { Routine.steps(routineSteps) }

    /// Notes a morning skipped on purpose, or takes it back when the skip is undone.
    func noteSkip(_ dayKey: String, on: Bool) {
        var list = skippedMornings.filter { $0 != dayKey }
        if on { list.append(dayKey) }
        skippedMornings = Array(list.suffix(30))
    }

    /// Called when the alarm's button opens the app. Used by the night test.
    func noteSnooze(at date: Date = .now) {
        snoozeLog = SnoozeLog.added(snoozeLog, dayKey: DayKey.make(date, calendar: .current))
    }

    func snoozes(on date: Date = .now) -> Int {
        snoozeLog[DayKey.make(date, calendar: .current)] ?? 0
    }

    func noteMissionOpened(at date: Date = .now) {
        missionOpenings = Array((missionOpenings + [date]).suffix(60))
    }

    func routineDone(on date: Date = .now) -> Set<Int> {
        Routine.done(routineDays, dayKey: DayKey.make(date, calendar: .current))
    }

    func toggleRoutine(_ index: Int, on date: Date = .now) {
        routineDays = Routine.toggled(routineDays, dayKey: DayKey.make(date, calendar: .current), index: index)
    }

    /// Keeps the first finished mission of a day. See `FloorTimes.appending`.
    func recordFloorTime(firedAt: Date, seconds: Int) {
        floorTimes = FloorTimes.appending(
            FloorTime(firedAt: firedAt, seconds: seconds),
            to: floorTimes,
            calendar: .current
        )
    }
}
