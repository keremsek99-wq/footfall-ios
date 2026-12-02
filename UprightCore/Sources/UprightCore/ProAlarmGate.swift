import Foundation

public enum ProAlarmGate {
    /// AlarmKit registrations stay only while the person is subscribed.
    /// Before onboarding there is nothing to remove.
    public static func shouldDisarm(onboarded: Bool, isPro: Bool) -> Bool {
        onboarded && !isPro
    }
}
