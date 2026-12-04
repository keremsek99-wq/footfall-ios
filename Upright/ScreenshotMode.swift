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

    /// Step count the step mission shows instead of reading the motion sensors.
    static let demoSteps = 27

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
        weekday.tone = .pulse
        var weekend = AlarmItem()
        weekend.hour = 9
        weekend.minute = 30
        weekend.weekdays = [1, 7]
        weekend.mission = .anchor
        weekend.tone = .sunrise
        weekend.wakeCheck = false

        var profile = UserProfile()
        profile.minutesToUp = 10
        profile.targetSeconds = 120
        profile.goal = String(localized: "A calm start, not a rush")
        profile.failureMode = String(localized: "I snooze until it's too late")

        let seconds = [312, 245, 198, 176, 150, 131, 102]
        store.floorTimes = seconds.enumerated().compactMap { offset, value in
            guard let day = calendar.date(byAdding: .day, value: offset - (seconds.count - 1), to: now) else { return nil }
            let fire = calendar.date(bySettingHour: 7, minute: 0, second: 0, of: day) ?? day
            return FloorTime(firedAt: fire, seconds: value)
        }
        store.profile = profile
        store.alarms = [weekday, weekend]
        store.streak = 7
        store.lastSuccess = now
        store.routineDays = [RoutineDay(dayKey: DayKey.make(now, calendar: calendar), done: [0, 1])]
        store.anchorCode = "5012345678900"
        store.onboarded = true
        store.isPro = true
    }
}

/// One screen per scene name.
struct ScreenshotRoot: View {
    /// Onboarding pages in order; the index is the step.
    static let onboardingSteps = ["hook", "minutes", "failure", "goal", "cost", "target", "time",
                                  "pick", "anchor", "practice", "plan", "commit"]

    @Environment(AppStore.self) private var store
    let scene: String

    var body: some View {
        switch scene {
        case "dawn":
            MissionView(alarm: store.alarms[0], showResult: true)
        case "mission", "light", "math":
            MissionView(alarm: store.alarms[0])
        case "paywall":
            PaywallView()
        case "settings":
            SettingsView()
        case "edit":
            AlarmEditView(alarm: store.alarms[0])
        case let name where Self.onboardingSteps.contains(name):
            let step = Self.onboardingSteps.firstIndex(of: name) ?? 0
            // Pages before the answers are given show them empty, as a new user sees them.
            OnboardingView(demoStep: step, profile: step < 4 ? UserProfile() : store.profile, draft: store.alarms[0])
        default:
            HomeView()
        }
    }
}
#endif
