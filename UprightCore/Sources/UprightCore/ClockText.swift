public enum ClockText {
    public static func hourMinute(hour: Int, minute: Int) -> String {
        let wrapped = ((hour % 24) + 24) % 24
        let shown = wrapped % 12 == 0 ? 12 : wrapped % 12
        return "\(shown):" + String(format: "%02d", minute)
    }

    public static func period(hour: Int) -> String {
        let wrapped = ((hour % 24) + 24) % 24
        return wrapped < 12 ? "AM" : "PM"
    }

    public static func spoken(hour: Int, minute: Int) -> String {
        "\(hourMinute(hour: hour, minute: minute)) \(period(hour: hour))"
    }
}
