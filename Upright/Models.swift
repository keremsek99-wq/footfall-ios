import Foundation
import Observation
import UprightCore

extension MissionID {
    var title: String {
        switch self {
        case .anchor: return "Anchor scan"
        case .math: return "Three sums"
        case .steps: return "Walk it off"
        case .photo: return "Spot photo"
        case .steady: return "Hold steady"
        case .memory: return "Memory pads"
        case .commitment: return "Say it back"
        }
    }

    var detail: String {
        switch self {
        case .anchor: return "Walk to the barcode you keep away from the bed and scan it."
        case .math: return "Solve three sums. This is the backup when a sensor cannot be used."
        case .steps: return "Walk until the step count is done. Standing by the bed does not count."
        case .photo: return "Photograph the same spot you set, such as the bathroom sink."
        case .steady: return "Hold the phone upright and still. A tilt starts the count over."
        case .memory: return "Watch the pads, then tap them back in order."
        case .commitment: return "Type the sentence you wrote the night before."
        }
    }

    var symbol: String {
        switch self {
        case .anchor: return "barcode.viewfinder"
        case .math: return "plus.forwardslash.minus"
        case .steps: return "figure.walk"
        case .photo: return "camera.viewfinder"
        case .steady: return "iphone.gen3"
        case .memory: return "square.grid.2x2"
        case .commitment: return "text.quote"
        }
    }

    func preview(difficulty: MissionDifficulty) -> String {
        switch self {
        case .anchor: return "Scan the registered barcode."
        case .math: return "Three addition problems."
        case .steps: return "\(StepMission.target(for: difficulty)) steps."
        case .photo: return "Match the saved spot."
        case .steady: return "Hold upright for \(Int(SteadyHold.required(for: difficulty))) seconds."
        case .memory: return "\(MemoryRound.length(for: difficulty)) pads, in order."
        case .commitment: return "Type your sentence."
        }
    }
}

struct AlarmItem: Codable, Identifiable, Equatable {
    var id: UUID
    var hour: Int
    var minute: Int
    /// Calendar weekday numbers, 1 = Sunday ... 7 = Saturday. Empty = one-off.
    var weekdays: Set<Int>
    var mission: MissionID
    var chainedMission: MissionID?
    var difficulty: MissionDifficulty
    var commitment: String
    var spotPhoto: Data?
    var wakeCheck: Bool
    var enabled: Bool
    /// Fixed alarms that re-ring after the main one until the mission is done.
    var backupIDs: [UUID]
    /// Fire date of the last armed backup. When this is in the past the chain must be re-armed.
    var backupUntil: Date?

    init(
        id: UUID = UUID(),
        hour: Int = 7,
        minute: Int = 0,
        weekdays: Set<Int> = [2, 3, 4, 5, 6],
        mission: MissionID = .anchor,
        chainedMission: MissionID? = nil,
        difficulty: MissionDifficulty = .steady,
        commitment: String = "",
        spotPhoto: Data? = nil,
        wakeCheck: Bool = true,
        enabled: Bool = true,
        backupIDs: [UUID] = [],
        backupUntil: Date? = nil
    ) {
        self.id = id
        self.hour = hour
        self.minute = minute
        self.weekdays = weekdays
        self.mission = mission
        self.chainedMission = chainedMission
        self.difficulty = difficulty
        self.commitment = commitment
        self.spotPhoto = spotPhoto
        self.wakeCheck = wakeCheck
        self.enabled = enabled
        self.backupIDs = backupIDs
        self.backupUntil = backupUntil
    }

    var recipe: MissionRecipe {
        MissionRecipe(primary: mission, chained: chainedMission, difficulty: difficulty)
    }

    var missionLine: String {
        if let chainedMission, chainedMission != mission {
            return "\(mission.title), then \(chainedMission.title)"
        }
        return mission.title
    }

    var timeText: String { String(format: "%02d:%02d", hour, minute) }

    private enum CodingKeys: String, CodingKey {
        case id, hour, minute, weekdays, mission, chainedMission, difficulty
        case commitment, spotPhoto, wakeCheck, enabled, backupIDs, backupUntil
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        hour = try c.decodeIfPresent(Int.self, forKey: .hour) ?? 7
        minute = try c.decodeIfPresent(Int.self, forKey: .minute) ?? 0
        weekdays = try c.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? [2, 3, 4, 5, 6]
        mission = try c.decodeIfPresent(MissionID.self, forKey: .mission) ?? .anchor
        chainedMission = try c.decodeIfPresent(MissionID.self, forKey: .chainedMission)
        difficulty = try c.decodeIfPresent(MissionDifficulty.self, forKey: .difficulty) ?? .steady
        commitment = try c.decodeIfPresent(String.self, forKey: .commitment) ?? ""
        spotPhoto = try c.decodeIfPresent(Data.self, forKey: .spotPhoto)
        wakeCheck = try c.decodeIfPresent(Bool.self, forKey: .wakeCheck) ?? true
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        backupIDs = try c.decodeIfPresent([UUID].self, forKey: .backupIDs) ?? []
        backupUntil = try c.decodeIfPresent(Date.self, forKey: .backupUntil)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(hour, forKey: .hour)
        try c.encode(minute, forKey: .minute)
        try c.encode(weekdays, forKey: .weekdays)
        try c.encode(mission, forKey: .mission)
        try c.encodeIfPresent(chainedMission, forKey: .chainedMission)
        try c.encode(difficulty, forKey: .difficulty)
        try c.encode(commitment, forKey: .commitment)
        try c.encodeIfPresent(spotPhoto, forKey: .spotPhoto)
        try c.encode(wakeCheck, forKey: .wakeCheck)
        try c.encode(enabled, forKey: .enabled)
        try c.encode(backupIDs, forKey: .backupIDs)
        try c.encodeIfPresent(backupUntil, forKey: .backupUntil)
    }

    /// Next date this alarm fires, strictly after `date`.
    func nextFire(after date: Date = .now) -> Date? {
        let cal = Calendar.current
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        if weekdays.isEmpty {
            return cal.nextDate(after: date, matching: comps, matchingPolicy: .nextTime)
        }
        return weekdays.compactMap { day -> Date? in
            var c = comps
            c.weekday = day
            return cal.nextDate(after: date, matching: c, matchingPolicy: .nextTime)
        }.min()
    }
}

/// Answers from the onboarding quiz. Used to personalise the plan and the paywall copy.
struct UserProfile: Codable, Equatable {
    var goal = ""
    var snoozesPerMorning = 0
    var failureMode = ""

    /// Estimate built only from the user's own answer and a 9-minute snooze.
    var snoozeHoursPerYear: Int { SnoozeMath.hoursPerYear(snoozesPerMorning: snoozesPerMorning) }
}

struct PendingWakeCheck: Codable, Equatable {
    var alarmID: UUID      // AlarmKit id of the wake-check alarm
    var fireDate: Date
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
            return "Alarm permission is off. Enable it in Settings."
        case .didNotSchedule(true):
            return "That did not schedule. Your previous alarm is still set."
        case .didNotSchedule(false):
            return "That did not schedule."
        }
    }
}

@Observable
final class AppStore {
    static let shared = AppStore()

    var alarms: [AlarmItem] = [] { didSet { save() } }
    var anchorCode: String? { didSet { save() } }
    var onboarded = false { didSet { save() } }
    var isPro = false { didSet { save() } }
    var streak = 0 { didSet { save() } }
    var lastSuccess: Date? { didSet { save() } }
    var wakeCheck: PendingWakeCheck? { didSet { save() } }
    /// Times the mission was finished. The first one each day is the feet-on-floor mark.
    var floorMarks: [Date] = [] { didSet { save() } }
    var profile = UserProfile() { didSet { save() } }
    var reviewRequested = false { didSet { save() } }
    var scheduleNotice: ScheduleNotice = .none

    /// Set by the App Intent when the alarm alert opens the app. Not persisted.
    var activeMissionAlarmID: UUID?

    private struct Snapshot: Codable {
        var alarms: [AlarmItem]
        var anchorCode: String?
        var onboarded: Bool
        var isPro: Bool
        var streak: Int
        var lastSuccess: Date?
        var wakeCheck: PendingWakeCheck?
        var floorMarks: [Date]?
        var profile: UserProfile?
        var reviewRequested: Bool?
    }

    @ObservationIgnored private let key = "upright.store.v1"
    @ObservationIgnored private var loading = false

    private init() { load() }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let s = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        loading = true
        alarms = s.alarms
        anchorCode = s.anchorCode
        onboarded = s.onboarded
        isPro = s.isPro
        streak = s.streak
        lastSuccess = s.lastSuccess
        wakeCheck = s.wakeCheck
        floorMarks = Array((s.floorMarks ?? []).suffix(14))
        profile = s.profile ?? UserProfile()
        reviewRequested = s.reviewRequested ?? false
        loading = false
    }

    private func save() {
        guard !loading else { return }
        let s = Snapshot(alarms: alarms, anchorCode: anchorCode, onboarded: onboarded,
                         isPro: isPro, streak: streak, lastSuccess: lastSuccess, wakeCheck: wakeCheck,
                         floorMarks: floorMarks, profile: profile, reviewRequested: reviewRequested)
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func alarm(for id: UUID?) -> AlarmItem? {
        guard let id else { return nil }
        return alarms.first { $0.id == id || $0.backupIDs.contains(id) }
    }

    var nextAlarm: (item: AlarmItem, date: Date)? {
        alarms.filter(\.enabled)
            .compactMap { a in a.nextFire().map { (a, $0) } }
            .min { $0.1 < $1.1 }
            .map { (item: $0.0, date: $0.1) }
    }

    func recordSuccess() {
        let cal = Calendar.current
        if let last = lastSuccess, cal.isDateInToday(last) { return }
        if let last = lastSuccess, cal.isDateInYesterday(last) {
            streak += 1
        } else {
            streak = 1
        }
        lastSuccess = .now
        floorMarks.append(.now)
        if floorMarks.count > 14 { floorMarks.removeFirst(floorMarks.count - 14) }
    }
}
