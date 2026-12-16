import SwiftUI
import UprightCore
import WidgetKit

/// Theme colours for views compiled into the widget extension too. Same values as `Theme`.
enum FaceColor {
    static let night = Color(red: 0.090, green: 0.078, blue: 0.180)     // #17142E
    static let sun = Color(red: 1.0, green: 0.478, blue: 0.239)         // #FF7A3D
    static let dawn = Color(red: 1.0, green: 0.957, blue: 0.886)        // #FFF4E2
    static let warning = Color(red: 1.0, green: 0.78, blue: 0.29)      // #FFC74A
}

extension String {
    /// First letter upper case, the rest as it is: "mercredi" → "Mercredi" for a label on its own.
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}

/// The words of one widget moment: the board's status at the entry date.
struct AlarmFace {
    let status: AlarmBoard.Status
    let now: Date
    /// False when the app has not written a board yet, or the keychain is still locked after a restart.
    var known = true
    var calendar: Calendar = .current

    var fire: Date? { status.fire }
    var ready: Bool { status.isReady }
    /// The widget has something to warn about: a time without backups, or a schedule that failed.
    var warns: Bool {
        switch status {
        case .unarmed, .blocked: return true
        case .noAlarm, .ready: return false
        }
    }

    /// 24-hour, like the alarm list on Home.
    var time: String {
        guard let fire else { return "--:--" }
        let c = calendar.dateComponents([.hour, .minute], from: fire)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    var day: String {
        guard let fire else { return "Footfall" }
        switch AlarmBoard.day(of: fire, at: now, calendar: calendar) {
        case .today: return String(localized: "Today")
        case .tomorrow: return String(localized: "Tomorrow")
        case .later: return fire.formatted(.dateTime.weekday(.wide)).capitalizedFirst
        }
    }

    var line: String {
        guard known else { return String(localized: "Open Footfall") }
        switch status {
        case .noAlarm: return String(localized: "No alarm set")
        case .ready: return String(localized: "Ready, backups armed")
        case .unarmed: return String(localized: "No backups. Open Footfall.")
        case .blocked: return String(localized: "Not scheduled. Open Footfall.")
        }
    }

    var symbol: String {
        if warns { return "exclamationmark.triangle.fill" }
        return ready ? "checkmark.seal.fill" : "alarm"
    }

    /// One sentence for VoiceOver.
    var spoken: String {
        fire == nil ? line : "\(day) \(time). \(line)"
    }
}

/// The app icon's mark: the sun resting on the floor line. Proportions from Brand/app-icon.svg.
struct HorizonMark: View {
    var width: CGFloat = 36

    var body: some View {
        let radius = width * 194 / 580
        let bar = width * 76 / 580
        VStack(spacing: 0) {
            Circle()
                .fill(FaceColor.sun)
                .frame(width: radius * 2, height: radius * 2)
                .widgetAccentable()
            Capsule()
                .fill(FaceColor.dawn)
                .frame(width: width, height: bar)
        }
        .accessibilityHidden(true)
    }
}

/// Lock Screen, under the clock: day, time, and whether it will hold.
struct RectangularFace: View {
    let face: AlarmFace

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(face.day, systemImage: "alarm.fill")
                .font(.system(.caption2, design: .rounded, weight: .semibold))
                .widgetAccentable()
            Text(face.time)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Label(face.line, systemImage: face.symbol)
                .font(.system(.caption2, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(face.spoken)
    }
}

/// Lock Screen circle: the time, with a warning sign in place of the alarm when it will not hold.
struct CircularFace: View {
    let face: AlarmFace
    /// The system's circle behind the face. Off when drawn outside a widget.
    var systemBackground = true

    var body: some View {
        ZStack {
            if systemBackground {
                AccessoryWidgetBackground()
            }
            VStack(spacing: 1) {
                Image(systemName: face.warns ? face.symbol : "alarm.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .widgetAccentable()
                Text(face.time)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(face.spoken)
    }
}

/// One line above the Lock Screen clock.
struct InlineFace: View {
    let face: AlarmFace

    var body: some View {
        if face.fire == nil {
            Label(face.line, systemImage: "alarm")
        } else {
            Label {
                Text(verbatim: "\(face.day) \(face.time)")
            } icon: {
                Image(systemName: face.warns ? face.symbol : "alarm.fill")
            }
        }
    }
}

/// Home Screen and StandBy. In StandBy the system drops the background and, at night, tints it red.
struct SmallFace: View {
    let face: AlarmFace

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Yorgan(mood: face.ready ? .asleep : .smug, width: 56, still: true)
                Spacer(minLength: 0)
                if face.warns {
                    Image(systemName: face.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(FaceColor.warning)
                }
            }
            Spacer(minLength: 0)
            Text(face.day)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
            Text(face.time)
                .font(.system(size: 46, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(face.line)
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(face.warns ? FaceColor.warning : .white.opacity(0.6))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(face.spoken)
    }
}
