public enum SnoozeMath {
    /// Hours per year from the user's own snooze count and a 9-minute snooze.
    /// Integer division matches the plan screen: 4 snoozes -> 219 hours.
    public static func hoursPerYear(snoozesPerMorning: Int, minutesPerSnooze: Int = 9) -> Int {
        guard snoozesPerMorning > 0, minutesPerSnooze > 0 else { return 0 }
        return snoozesPerMorning * minutesPerSnooze * 365 / 60
    }
}
