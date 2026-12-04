import SwiftUI
import UprightCore

/// Profile quiz -> setup -> a timed practice run -> personal plan -> permission.
/// The paywall follows immediately (see RootView). The practice run is the one place
/// the product can be felt before paying, so it comes before the plan.
/// Every number shown to the user is derived from their own answers. No invented statistics,
/// no testimonials: add a social-proof step only when there are real App Store reviews to quote.
struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step: Int, CaseIterable {
        case hook, goal, snoozes, failure, time, mission, anchor, practice, plan, permission
    }

    @State private var step: Step = .hook
    @State private var profile = UserProfile()
    @State private var draft = AlarmItem()
    @State private var wake = Calendar.current.date(from: DateComponents(hour: 7, minute: 0)) ?? .now
    @State private var showScanner = false
    @State private var permissionDenied = false
    @State private var showPractice = false
    /// Seconds the practice run took. Nil until one is finished.
    @State private var practiceSeconds: Int?

    private let goals = ["Stop snoozing", "Wake up earlier", "Never be late again", "Build a morning routine"]
    private let snoozeOptions: [(label: String, value: Int)] = [
        ("I don't snooze", 0), ("1 to 2 times", 2), ("3 to 5 times", 4), ("6 or more", 7)
    ]
    private let failures = [
        "I turn it off and fall back asleep",
        "I snooze until it's too late",
        "I stay in bed on my phone",
        "I sleep straight through it"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 12) {
                if step != .hook {
                    Button(action: back) {
                        Image(systemName: "chevron.left").foregroundStyle(Theme.inkDim)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Back")
                }
                ProgressView(value: Double(step.rawValue + 1), total: Double(Step.allCases.count))
                    .tint(Theme.sun)
                    .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
            }
            ScrollView { content.frame(maxWidth: .infinity, alignment: .leading) }
                .scrollBounceBehavior(.basedOnSize)
            PrimaryButton(title: buttonTitle, enabled: canContinue, action: next)
        }
        .padding(24)
        .nightScreen()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: step)
        .sheet(isPresented: $showScanner) {
            AnchorScanView(mode: .register) { code in
                store.anchorCode = code
                showScanner = false
            }
        }
        .fullScreenCover(isPresented: $showPractice) {
            PracticeRunView(
                mission: draft.mission,
                onFinish: { seconds in
                    practiceSeconds = seconds
                    showPractice = false
                },
                onCancel: { showPractice = false }
            )
        }
    }

    // MARK: Pages

    @ViewBuilder private var content: some View {
        switch step {
        case .hook:
            VStack(alignment: .leading, spacing: 16) {
                Wordmark(size: 32)
                page("How long does it take you to get out of bed?",
                     "Footfall times it, from the first ring to your feet on the floor, and helps you shorten it. Three questions first.")
            }
        case .goal:
            choices("What do you want from your mornings?", options: goals, selected: profile.goal) {
                profile.goal = $0
                advanceAfterPick()
            }
        case .snoozes:
            choices("How often do you snooze on a normal morning?",
                    options: snoozeOptions.map(\.label),
                    selected: snoozeOptions.first { $0.value == profile.snoozesPerMorning && answeredSnoozes }?.label ?? "") { label in
                profile.snoozesPerMorning = snoozeOptions.first { $0.label == label }?.value ?? 0
                answeredSnoozes = true
                advanceAfterPick()
            }
        case .failure:
            choices("What usually goes wrong?", options: failures, selected: profile.failureMode) {
                profile.failureMode = $0
                advanceAfterPick()
            }
        case .time:
            VStack(alignment: .leading, spacing: 16) {
                page("When do you need to be up?", "You can add more alarms later.")
                DatePicker("", selection: $wake, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
            }
        case .mission:
            VStack(alignment: .leading, spacing: 12) {
                page("Pick your mission", recommendation)
                ForEach(MissionKind.starter) { kind in
                    optionCard(title: kind.title, detail: kind.detail, symbol: kind.symbol,
                               selected: draft.mission == kind) { draft.mission = kind }
                }
            }
        case .anchor:
            VStack(alignment: .leading, spacing: 16) {
                page("Set your anchor",
                     "Scan the barcode of something that lives far from your bed. Toothpaste works. Tomorrow you scan it again to end the alarm.")
                optionCard(title: store.anchorCode == nil ? "Scan anchor" : "Anchor saved",
                           detail: nil,
                           symbol: store.anchorCode == nil ? "barcode.viewfinder" : "checkmark.seal.fill",
                           selected: store.anchorCode != nil) { showScanner = true }
            }
        case .practice:
            VStack(alignment: .leading, spacing: 16) {
                page("Try it once",
                     "This is tomorrow morning, awake. The clock runs until your mission is done.")
                if let practiceSeconds {
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("FEET ON THE FLOOR IN").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                            Text(FloorTimes.clock(practiceSeconds)).font(Theme.numeral(56)).foregroundStyle(Theme.ink)
                                .accessibilityLabel(FloorTimes.spoken(practiceSeconds))
                            Text("That was awake. From tomorrow Footfall keeps this time every morning, starting at the first ring.")
                                .font(.footnote).foregroundStyle(Theme.inkDim)
                        }
                    }
                    Button("Run it again") { showPractice = true }
                        .font(Theme.label).foregroundStyle(Theme.sun).frame(minHeight: 44)
                } else {
                    optionCard(title: "Start the practice run", detail: practiceDetail,
                               symbol: draft.mission.symbol, selected: false) { showPractice = true }
                }
            }
        case .plan:
            planPage
        case .permission:
            VStack(alignment: .leading, spacing: 12) {
                page("Let it ring on silent",
                     "The system alarm rings through Silent and Focus, like the Clock app.")
                if permissionDenied {
                    Text("Alarm permission is off. Enable it in Settings, then continue.")
                        .font(Theme.body).foregroundStyle(Theme.sun)
                }
            }
        }
    }

    @State private var answeredSnoozes = false

    private var planPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("YOUR PLAN").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text(draft.timeText).font(Theme.numeral(72)).foregroundStyle(Theme.ink)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    planRow("target", "Goal", profile.goal)
                    planRow(draft.mission.symbol, "Mission", draft.mission.title)
                    planRow("stopwatch", "Time to floor", practiceSeconds.map(FloorTimes.clock) ?? "Timed from tomorrow")
                    planRow("arrow.counterclockwise", "Wake check", "5 minutes after the mission")
                }
            }
            if profile.snoozeHoursPerYear > 0 {
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(profile.snoozeHoursPerYear) hours a year")
                            .font(Theme.numeral(30)).foregroundStyle(Theme.ink)
                        Text("That is what \(profile.snoozesPerMorning) snoozes of 9 minutes every morning add up to. Estimated from your answer.")
                            .font(.footnote).foregroundStyle(Theme.inkDim)
                    }
                }
            }
        }
    }

    // MARK: Building blocks

    private func page(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.title).foregroundStyle(Theme.ink)
            Text(subtitle).font(Theme.body).foregroundStyle(Theme.inkDim)
        }
    }

    private func choices(_ title: String, options: [String], selected: String,
                         pick: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.title).foregroundStyle(Theme.ink)
            ForEach(options, id: \.self) { option in
                optionCard(title: option, detail: nil, symbol: nil, selected: selected == option) { pick(option) }
            }
        }
    }

    private func optionCard(title: String, detail: String?, symbol: String?, selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let symbol {
                    Image(systemName: symbol).font(.title2).foregroundStyle(Theme.sun)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(Theme.ink)
                    if let detail {
                        Text(detail).font(.subheadline).foregroundStyle(Theme.inkDim)
                    }
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.sun : Theme.inkDim)
            }
            .padding(18)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(selected ? Theme.sun : Theme.line, lineWidth: selected ? 1.5 : 1))
        }
    }

    private func planRow(_ symbol: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.sun).frame(width: 24)
            Text(label).foregroundStyle(Theme.inkDim)
            Spacer()
            Text(value).foregroundStyle(Theme.ink).multilineTextAlignment(.trailing)
        }
        .font(Theme.body)
    }

    /// Mission advice follows from the stated failure mode.
    private var recommendation: String {
        switch profile.failureMode {
        case failures[0], failures[2]:
            return "You said you stay in bed after the alarm. Walking needs no setup. The anchor is the strictest."
        default:
            return "This is what stands between you and silence. Walking needs no setup."
        }
    }

    private var practiceDetail: String {
        switch draft.mission {
        case .steps: return "Walk \(StepMission.wakeCheckTarget) steps. Takes about ten seconds."
        case .anchor: return "Scan your anchor once more."
        case .photo, .math: return "Solve one sum."
        }
    }

    /// A single-choice page moves on by itself, so one tap answers it.
    /// If the page changed in the meantime the tap is ignored.
    private func advanceAfterPick() {
        let answered = step
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            if step == answered && canContinue { next() }
        }
    }

    // MARK: Flow

    private var buttonTitle: String {
        switch step {
        case .hook: return "Start"
        case .practice: return practiceSeconds == nil ? "Skip for now" : "Continue"
        case .plan: return "Looks right"
        case .permission: return "Allow alarms"
        default: return "Continue"
        }
    }

    private var canContinue: Bool {
        switch step {
        case .goal: return !profile.goal.isEmpty
        case .snoozes: return answeredSnoozes
        case .failure: return !profile.failureMode.isEmpty
        case .anchor: return store.anchorCode != nil
        default: return true
        }
    }

    private func back() {
        var previous = step.rawValue - 1
        if Step(rawValue: previous) == .anchor && draft.mission != .anchor { previous -= 1 }
        step = Step(rawValue: previous) ?? .hook
    }

    private func next() {
        switch step {
        case .time:
            let c = Calendar.current.dateComponents([.hour, .minute], from: wake)
            draft.hour = c.hour ?? 7
            draft.minute = c.minute ?? 0
            step = .mission
        case .mission:
            if draft.mission == .steps { StepSensor.requestAccess() }
            step = draft.mission == .anchor ? .anchor : .practice
        case .permission:
            Task {
                let ok = await AlarmScheduler.requestAuthorization()
                guard ok else { permissionDenied = true; return }
                // Not scheduled yet: alarms are armed only after the subscription starts (see RootView).
                store.profile = profile
                store.alarms = [draft]
                store.onboarded = true
            }
        default:
            step = Step(rawValue: step.rawValue + 1) ?? .permission
        }
    }
}

/// The mission, timed, with nothing at stake. Shorter than the real one.
private struct PracticeRunView: View {
    let mission: MissionKind
    let onFinish: (Int) -> Void
    let onCancel: () -> Void
    @State private var start = Date.now

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.night.ignoresSafeArea()
            VStack(spacing: 0) {
                FloorClockHeader(start: start, label: "PRACTICE RUN")
                MissionProof(
                    mission: mission,
                    alarmID: nil,
                    sums: 1,
                    fallbackSums: 2,
                    steps: StepMission.wakeCheckTarget
                ) {
                    onFinish(FloorTimes.seconds(from: start, to: .now))
                }
            }
            Button(action: onCancel) {
                Image(systemName: "xmark").foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close")
            .padding(.leading, 12)
        }
        .preferredColorScheme(.dark)
    }
}
