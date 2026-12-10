import Foundation

/// What works without Pro (product spec, Faz 1): one alarm, with everything that makes it
/// ring and end — backups, the mission, the wake check. Pro adds more alarms, Insights and
/// the full tone list. The free alarm keeps the whole promise.
public enum FreeTier {
    public static let alarmLimit = 1

    public struct Slot: Equatable, Sendable {
        public var id: UUID
        public var enabled: Bool

        public init(id: UUID, enabled: Bool) {
            self.id = id
            self.enabled = enabled
        }
    }

    /// The alarm that rings without Pro: the first one that is on, in list order.
    public static func freeAlarm(_ alarms: [Slot]) -> UUID? {
        alarms.first(where: \.enabled)?.id
    }

    /// May AlarmKit hold this alarm? Always with Pro; otherwise only the free alarm.
    public static func mayArm(_ id: UUID, isPro: Bool, alarms: [Slot]) -> Bool {
        isPro || freeAlarm(alarms) == id
    }

    /// Without Pro an alarm can be turned on while no other alarm is on.
    public static func mayEnable(_ id: UUID, isPro: Bool, alarms: [Slot]) -> Bool {
        isPro || !alarms.contains { $0.enabled && $0.id != id }
    }

    /// Without Pro, adding stops at the limit.
    public static func mayAdd(existing: Int, isPro: Bool) -> Bool {
        isPro || existing < alarmLimit
    }

    /// Alarms that are on but stay silent without Pro. Only happens when a plan ends
    /// with several alarms on.
    public static func paused(_ alarms: [Slot], isPro: Bool) -> Set<UUID> {
        guard !isPro else { return [] }
        let free = freeAlarm(alarms)
        return Set(alarms.filter { $0.enabled && $0.id != free }.map(\.id))
    }

    /// The paywall after onboarding shows until a plan starts or the person picks the free alarm.
    public static func showsFirstRunPaywall(onboarded: Bool, isPro: Bool, choseFree: Bool) -> Bool {
        onboarded && !isPro && !choseFree
    }
}
