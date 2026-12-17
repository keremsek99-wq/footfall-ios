#if DEBUG
import SwiftUI
import UprightCore

/// Debug builds only. Launched with `-screenshot <scene>`, the app fills the store with a
/// sample week and shows one screen, for App Store screenshots taken in the simulator
/// (.github/workflows/screenshots.yml). It never runs StoreKit or AlarmKit.
enum ScreenshotMode {
    static let scene: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screenshot"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }()

    static var active: Bool { scene != nil }


    @MainActor
    static func seed(_ store: AppStore) {
        let calendar = Calendar.current
        let now = Date.now
        // The mission screen counts from the alarm's time: set it a minute ago.
        let minuteAgo = calendar.dateComponents([.hour, .minute], from: now.addingTimeInterval(-60))

        var weekday = AlarmItem()
        let live = ["mission", "light", "math"].contains(scene ?? "")
        weekday.hour = live ? (minuteAgo.hour ?? 7) : 7
        weekday.minute = live ? (minuteAgo.minute ?? 0) : 0
        weekday.weekdays = [2, 3, 4, 5, 6]
        weekday.mission = scene == "light" ? .light : (scene == "math" ? .math : .steps)
        weekday.tone = .sunrise
        // Backups armed well ahead, so Home shows the ready state.
        weekday.backupUntil = now.addingTimeInterval(4 * 86_400)
        var weekend = AlarmItem()
        weekend.hour = 9
        weekend.minute = 30
        weekend.weekdays = [1, 7]
        weekend.mission = .anchor
        weekend.tone = .sunrise
        weekend.wakeCheck = false
        weekend.backupUntil = now.addingTimeInterval(4 * 86_400)

        var profile = UserProfile()
        profile.minutesToUp = 10
        profile.targetSeconds = 120
        profile.goal = String(localized: "A calm start, not a rush")
        profile.failureMode = String(localized: "I snooze until it's too late")

        // Three weeks; the last seven are the week the other screens show.
        let seconds = [402, 380, 455, 330, 298, 365, 340, 290, 310, 275, 260, 330, 240, 220,
                       312, 245, 198, 176, 150, 131, 102]
        store.floorTimes = seconds.enumerated().compactMap { offset, value in
            guard let day = calendar.date(byAdding: .day, value: offset - (seconds.count - 1), to: now) else { return nil }
            // Weekend alarms are later, as many people set them.
            let hour = calendar.isDateInWeekend(day) ? 8 : 7
            let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
            return FloorTime(firedAt: fire, seconds: value)
        }
        store.profile = profile
        store.alarms = [weekday, weekend]
        store.streak = 7
        store.wins = 8
        store.lastSuccess = now
        store.routineDays = [RoutineDay(dayKey: DayKey.make(now, calendar: calendar), done: [0, 1])]
        store.anchorCode = "5012345678900"
        store.onboarded = true
        store.isPro = true
    }
}

extension ScreenshotMode {
    /// Sleep for the seeded mornings: longer nights before the quicker mornings, as in the
    /// research. Stands in for Health, which has no data in the simulator.
    static func sampleSleep(_ mornings: [FloorTime]) -> SleepLink? {
        SleepLink.make(mornings.map { morning in
            let hours = 8.2 - Double(morning.seconds - 100) / 150
            return SleepLink.Pair(sleep: hours * 3600, seconds: morning.seconds)
        })
    }
}

/// One screen per scene name.
struct ScreenshotRoot: View {
    /// Onboarding pages in order; the index is the step.
    static let onboardingSteps = ["trial", "time", "ritual", "permissions", "commit"]

    @Environment(AppStore.self) private var store
    let scene: String

    var body: some View {
        switch scene {
        case "dawn":
            MissionView(alarm: store.alarms[0], showResult: true)
        case "mission", "light", "math":
            MissionView(alarm: store.alarms[0])
        case "paywall":
            PaywallView(onContinueFree: {})
        case "pro":
            PaywallView()
        case "settings":
            SettingsView()
        case "insights":
            InsightsView()
        case "sleep":
            InsightsView(startAtBottom: true)
        case "widgets":
            WidgetGallery()
        case "lost":
            LostAndFoundView()
        case "missed":
            VStack {
                MissedMorningCard(alarm: AppStore.shared.alarms.first ?? AlarmItem()) {}
                Spacer()
            }
            .padding(20)
            .nightScreen()
        case "edit":
            AlarmEditView(alarm: store.alarms[0])
        case let name where Self.onboardingSteps.contains(name):
            let step = Self.onboardingSteps.firstIndex(of: name) ?? 0
            OnboardingView(demoStep: step, profile: store.profile, draft: store.alarms[0])
        default:
            HomeView()
        }
    }
}
/// The next-alarm widget's faces on a mock Lock Screen and in StandBy, for design review.
/// Real widgets cannot be captured from the simulator in CI.
struct WidgetGallery: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        // An evening clock that matches the 9:41 status bar of the screenshots.
        let now = Calendar.current.date(bySettingHour: 21, minute: 41, second: 0, of: .now) ?? .now
        let status = store.widgetBoard.status(at: now, calendar: .current)
        let face = AlarmFace(status: status, now: now)
        let unarmed = AlarmFace(status: .unarmed(status.fire ?? now), now: now)
        ScrollView {
            VStack(spacing: 18) {
                // Lock Screen
                VStack(spacing: 10) {
                    InlineFace(face: face)
                        .font(.system(size: 17, weight: .semibold))
                    Text(now, format: .dateTime.hour().minute())
                        .font(.system(size: 88, weight: .bold, design: .rounded))
                    HStack(spacing: 12) {
                        CircularFace(face: face, systemBackground: false)
                            .frame(width: 72, height: 72)
                            .background(.white.opacity(0.14), in: Circle())
                        RectangularFace(face: face)
                            .frame(width: 168, height: 72)
                    }
                    RectangularFace(face: unarmed)
                        .frame(width: 252, height: 72)
                }
                .foregroundStyle(.white)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(colors: [Color(red: 0.13, green: 0.15, blue: 0.30), Color(red: 0.42, green: 0.22, blue: 0.28)],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 28, style: .continuous)
                )
                // Home Screen and StandBy (black, no background)
                HStack(spacing: 14) {
                    SmallFace(face: face)
                        .padding(16)
                        .frame(width: 170, height: 170)
                        .background(FaceColor.night, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    SmallFace(face: unarmed)
                        .padding(16)
                        .frame(width: 170, height: 170)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.1)))
                }
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
    }
}
#endif
