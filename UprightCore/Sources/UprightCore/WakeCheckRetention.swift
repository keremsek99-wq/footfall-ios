import Foundation

public struct HeldWakeCheck: Equatable, Sendable {
    public var alarmID: UUID
    public var fireDate: Date

    public init(alarmID: UUID, fireDate: Date) {
        self.alarmID = alarmID
        self.fireDate = fireDate
    }
}

public enum WakeCheckRetention {
    public struct Revoke: Equatable, Sendable {
        public var kept: HeldWakeCheck?
        /// A quiet AlarmKit registration has to come down while the plan is off.
        /// A ringing alarm is never cancelled here.
        public var cancelQuietAlarm: Bool

        public init(kept: HeldWakeCheck?, cancelQuietAlarm: Bool) {
            self.kept = kept
            self.cancelQuietAlarm = cancelQuietAlarm
        }
    }

    public enum Restore: Equatable, Sendable {
        /// Schedule this same id at this same fire date.
        case reschedule(HeldWakeCheck)
        /// Already alerting. Do not schedule again.
        case leaveRinging(HeldWakeCheck)
        case clear
    }

    /// Not Pro. An empty entitlement scan still reaches this path.
    /// A pending check stays in the store so a later true reading can put it back.
    /// A quiet registration is cancelled. A ringing alarm is left alone.
    /// A quiet check whose fire time has passed is dropped.
    public static func revoke(held: HeldWakeCheck?, now: Date, ringing: Bool) -> Revoke {
        guard let held else {
            return Revoke(kept: nil, cancelQuietAlarm: false)
        }
        if ringing {
            return Revoke(kept: held, cancelQuietAlarm: false)
        }
        if held.fireDate > now {
            return Revoke(kept: held, cancelQuietAlarm: true)
        }
        return Revoke(kept: nil, cancelQuietAlarm: true)
    }

    /// Pro again. Recreate the alarm only when it has not fired and is not ringing.
    public static func restore(held: HeldWakeCheck?, now: Date, ringing: Bool) -> Restore {
        guard let held else { return .clear }
        if ringing { return .leaveRinging(held) }
        if held.fireDate > now { return .reschedule(held) }
        return .clear
    }
}

public enum WakeCheckLink {
    /// The wake id is derived from the parent alarm and the day the check was armed.
    public static func parentID(
        wakeID: UUID,
        alarmIDs: [UUID],
        scheduledAt: Date,
        calendar: Calendar
    ) -> UUID? {
        let day = DayKey.make(scheduledAt, calendar: calendar)
        return alarmIDs.first { AlarmIdentity.wake(alarmID: $0, dayKey: day) == wakeID }
    }
}
