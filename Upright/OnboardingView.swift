import SwiftUI

/// Profile quiz -> setup -> personal plan -> permission. The paywall follows immediately (see RootView).
/// Every number shown to the user is derived from their own answers. No invented statistics,
/// no testimonials: add a social-proof step only when there are real App Store reviews to quote.
struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step: Int, CaseIterable {
        case hook, goal, snoozes, failure, time, mission, anchor, plan, permission
    }

    @State private var step: Step = .hook
    @State private var profile = UserProfile()
    @State private var draft = AlarmItem()
    @State private var wake = Calendar.current.date(from: DateComponents(hour: 7, minute: 0)) ?? .now
    @State private var showScanner = false
    @State private var permissionDenied = false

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
    }

    // MARK: Pages

    @ViewBuilder private var content: some View {
        switch step {
        case .hook:
            VStack(alignment: .leading, spacing: 16) {
                Wordmark(size: 32)
                page("You don't oversleep.\nYou dismiss it.",
                     "Three questions, then an alarm you can't end from bed.")
            }
        case .goal:
            choices("What do you want from your mornings?", options: goals, selected: profile.goal) {
                profile.goal = $0
            }
        case .snoozes:
            choices("How often do you snooze on a normal morning?",
                    options: snoozeOptions.map(\.label),
                    selected: snoozeOptions.first { $0.value == profile.snoozesPerMorning && answeredSnoozes }?.label ?? "") { label in
                profile.snoozesPerMorning = snoozeOptions.first { $0.label == label }?.value ?? 0
                answeredSnoozes = true
            }
        case .failure:
            choices("What usually goes wrong?", options: failures, selected: profile.failureMode) {
                profile.failureMode = $0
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
            return "You said you stay in bed after the alarm. The anchor forces you to walk away from it."
        default:
            return "This is what stands between you and silence."
        }
    }

    // MARK: Flow

    private var buttonTitle: String {
        switch step {
        case .hook: return "Start"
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
            step = draft.mission == .anchor ? .anchor : .plan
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
