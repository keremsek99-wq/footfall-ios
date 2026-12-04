import Foundation

/// Phase 0 of the product spec: prove on a physical iPhone that the alarm rings.
/// Gate G0 is 7 nights on 2 devices with zero misses. Each night tests one condition.
public enum NightCondition: String, Codable, CaseIterable, Sendable {
    case locked, silent, focus, forceQuit, lowPower, ignoreMission, restart

    public var title: String {
        switch self {
        case .locked: return "Locked, charging"
        case .silent: return "Silent mode on"
        case .focus: return "Sleep Focus on"
        case .forceQuit: return "App force-quit"
        case .lowPower: return "Low Power Mode on"
        case .ignoreMission: return "Backup chain"
        case .restart: return "After a restart"
        }
    }

    /// What to do before bed, and in the morning where it matters.
    public var instructions: String {
        switch self {
        case .locked:
            return "Lock the phone and leave it charging as on any night."
        case .silent:
            return "Turn on Silent mode with the side switch or Action button. The alarm should still ring."
        case .focus:
            return "Turn on the Sleep Focus or Do Not Disturb. The alarm should still ring and show on the lock screen."
        case .forceQuit:
            return "Swipe Footfall away in the app switcher before bed. The alarm is held by iOS and should still ring."
        case .lowPower:
            return "Turn on Low Power Mode in Control Center and leave the phone off the charger."
        case .ignoreMission:
            return "In the morning, tap Stop and do not open the mission. A backup should ring every 3 minutes. Note how many rang, then finish the mission."
        case .restart:
            return "Restart the phone before bed and do not open Footfall afterwards."
        }
    }
}

public enum RingAnswer: String, Codable, CaseIterable, Sendable {
    case onTime, late, didNotRing

    public var title: String {
        switch self {
        case .onTime: return "On time"
        case .late: return "Late"
        case .didNotRing: return "Did not ring"
        }
    }
}

/// One night. Times are filled in by the app where it can see them; the answers are the tester's.
public struct NightRecord: Codable, Equatable, Sendable {
    public var dayKey: String
    public var condition: NightCondition
    public var scheduled: Date?
    public var opened: Date?
    public var finished: Date?
    public var rang: RingAnswer?
    public var soundRight: Bool?
    public var backupsRang: Int?
    public var note: String

    public init(dayKey: String, condition: NightCondition, scheduled: Date? = nil, opened: Date? = nil,
                finished: Date? = nil, rang: RingAnswer? = nil, soundRight: Bool? = nil,
                backupsRang: Int? = nil, note: String = "") {
        self.dayKey = dayKey
        self.condition = condition
        self.scheduled = scheduled
        self.opened = opened
        self.finished = finished
        self.rang = rang
        self.soundRight = soundRight
        self.backupsRang = backupsRang
        self.note = note
    }

    /// A late or missing alarm fails the gate. So does the backup chain night with no backups.
    public var isMiss: Bool {
        if rang == .late || rang == .didNotRing { return true }
        if condition == .ignoreMission, let backupsRang, backupsRang == 0 { return true }
        return false
    }

    public var isAnswered: Bool {
        rang != nil && (condition != .ignoreMission || backupsRang != nil)
    }
}

public struct NightTestStatus: Equatable, Sendable {
    public let answered: Int
    public let misses: Int
    public let needed: Int

    public var passed: Bool { answered >= needed && misses == 0 }

    public var text: String {
        if passed { return "Passed on this iPhone: \(answered) nights, no misses." }
        if misses > 0 {
            let missText = misses == 1 ? "1 miss" : "\(misses) misses"
            let nightText = answered == 1 ? "1 night" : "\(answered) nights"
            return "\(missText) in \(nightText). The gate needs zero."
        }
        return "Night \(min(answered + 1, needed)) of \(needed). No misses so far."
    }
}

public enum NightTest {
    public static let nights = 7
    public static let order = NightCondition.allCases

    /// The condition for the next unanswered night: the plan's order, skipping ones already done.
    public static func nextCondition(_ records: [NightRecord]) -> NightCondition {
        let done = Set(records.filter(\.isAnswered).map(\.condition))
        return order.first { !done.contains($0) } ?? .locked
    }

    public static func status(_ records: [NightRecord]) -> NightTestStatus {
        let answered = records.filter(\.isAnswered)
        return NightTestStatus(answered: answered.count, misses: answered.filter(\.isMiss).count, needed: nights)
    }

    /// Replaces the record for the same day, or adds it.
    public static func upsert(_ record: NightRecord, into records: [NightRecord]) -> [NightRecord] {
        var records = records
        if let i = records.firstIndex(where: { $0.dayKey == record.dayKey }) {
            records[i] = record
        } else {
            records.append(record)
        }
        return Array(records.suffix(30))
    }

    /// Seconds from the scheduled time to opening the mission, when both are known.
    public static func response(_ record: NightRecord) -> Int? {
        guard let scheduled = record.scheduled, let opened = record.opened, opened >= scheduled else { return nil }
        return Int(opened.timeIntervalSince(scheduled))
    }

    /// Plain text to send to whoever reads the results.
    public static func report(_ records: [NightRecord], device: String, system: String, build: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        func time(_ date: Date?) -> String { date.map(formatter.string(from:)) ?? "-" }
        var lines = ["Footfall night test", "Device: \(device)", "iOS: \(system)", "Build: \(build)",
                     status(records).text, ""]
        for record in records {
            lines.append("\(record.dayKey) · \(record.condition.title)")
            lines.append("  scheduled \(time(record.scheduled)), opened \(time(record.opened)), mission done \(time(record.finished))")
            var answers = ["rang: \(record.rang?.title ?? "not answered")"]
            if let sound = record.soundRight { answers.append("sound right: \(sound ? "yes" : "no")") }
            if let backups = record.backupsRang { answers.append("backups heard: \(backups)") }
            if record.isMiss { answers.append("MISS") }
            lines.append("  " + answers.joined(separator: ", "))
            if !record.note.isEmpty { lines.append("  note: \(record.note)") }
        }
        return lines.joined(separator: "\n")
    }
}
