import SwiftUI
import UIKit
import UprightCore

/// Onboarding sells one promise: a shorter time from the first ring to your feet on the floor.
/// Order: the promise, three questions, what the answer adds up to in a year, a target,
/// setup, a timed practice run, the plan, and a held commitment that asks for alarm permission.
/// The paywall follows (see RootView). Every figure comes from the person's own answers or
/// the practice run. No invented statistics and no testimonials.
struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    private enum Step: Int, CaseIterable {
        case hook, minutes, failure, goal, cost, target, time, mission, anchor, practice, plan, commit
    }

    @State private var step: Step = .hook
    @State private var profile = UserProfile()
    @State private var draft = AlarmItem()
    @State private var wake = Calendar.current.date(from: DateComponents(hour: 7, minute: 0)) ?? .now
    @State private var everyDay = false
    @State private var showScanner = false
    @StateObject private var tagReader = TagReader()
    @State private var showPractice = false
    /// Seconds the practice run took. Nil until one is finished.
    @State private var practiceSeconds: Int?
    @State private var permissionDenied = false
    @State private var committing = false

    init() {}

    #if DEBUG
    /// Opens on one step with sample answers. Only the screenshot mode uses it.
    init(demoStep: Int, profile: UserProfile, draft: AlarmItem? = nil) {
        _step = State(initialValue: Step(rawValue: demoStep) ?? .hook)
        _profile = State(initialValue: profile)
        if let draft { _draft = State(initialValue: draft) }
    }
    #endif

    private let failures = [
        String(localized: "I turn it off and fall back asleep"),
        String(localized: "I snooze until it's too late"),
        String(localized: "I stay in bed on my phone"),
        String(localized: "I sleep straight through it")
    ]
    private let goals = [
        String(localized: "A calm start, not a rush"),
        String(localized: "Time to move before work"),
        String(localized: "Never being late again"),
        String(localized: "Feeling in control of my day")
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
            if step == .commit {
                VStack(spacing: 10) {
                    HoldButton(title: "Hold to commit", enabled: !committing, onComplete: commit)
                    Text("Next, iOS asks to let Footfall ring as an alarm.")
                        .font(.footnote).foregroundStyle(Theme.inkDim)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            } else if showsContinue {
                PrimaryButton(title: buttonTitle, enabled: canContinue, action: next)
                if step == .practice && practiceSeconds == nil {
                    Button("Skip for now") { step = .plan }
                        .font(Theme.label).foregroundStyle(Theme.inkDim)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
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
            hookPage
        case .minutes:
            choices(String(localized: "When your alarm rings, how long until you're out of bed?"),
                    options: MorningMath.answers.map(\.label),
                    selected: MorningMath.answers.first { $0.minutes == profile.minutesToUp }?.label ?? "") { label in
                profile.minutesToUp = MorningMath.answers.first { $0.label == label }?.minutes
                advanceAfterPick()
            }
        case .failure:
            choices(String(localized: "What usually happens?"), options: failures, selected: profile.failureMode) {
                profile.failureMode = $0
                advanceAfterPick()
            }
        case .goal:
            choices(String(localized: "What would a faster start give you?"), options: goals, selected: profile.goal) {
                profile.goal = $0
                advanceAfterPick()
            }
        case .cost:
            costPage
        case .target:
            targetPage
        case .time:
            VStack(alignment: .leading, spacing: 16) {
                page(String(localized: "When do you need to be up?"), String(localized: "You can add more alarms later."))
                DatePicker("", selection: $wake, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                Picker("Days", selection: $everyDay) {
                    Text("Weekdays").tag(false)
                    Text("Every day").tag(true)
                }
                .pickerStyle(.segmented)
            }
        case .mission:
            VStack(alignment: .leading, spacing: 12) {
                page(String(localized: "Pick your mission"), recommendation)
                ForEach(MissionKind.starter) { kind in
                    optionCard(title: kind.title, detail: kind.detail, symbol: kind.symbol,
                               selected: draft.mission == kind) { draft.mission = kind }
                }
            }
        case .anchor:
            VStack(alignment: .leading, spacing: 16) {
                page(String(localized: "Set your anchor"),
                     String(localized: "Something that lives far from your bed. Tomorrow you scan it again to end the alarm."))
                let saved = store.anchorCode
                optionCard(title: saved.map { !AnchorCode.isTag($0) } == true ? String(localized: "Barcode saved") : String(localized: "Scan a barcode"),
                           detail: String(localized: "Toothpaste, a coffee jar. Anything with a barcode."),
                           symbol: "barcode.viewfinder",
                           selected: saved.map { !AnchorCode.isTag($0) } == true) { showScanner = true }
                if TagReader.usable {
                    optionCard(title: saved.map(AnchorCode.isTag) == true ? String(localized: "Tag saved") : String(localized: "Tap an NFC tag"),
                               detail: String(localized: "Any NFC sticker. Faster than a barcode and works in the dark."),
                               symbol: "wave.3.right",
                               selected: saved.map(AnchorCode.isTag) == true) {
                        tagReader.read(prompt: String(localized: "Hold the top of your iPhone near the tag you want as your anchor.")) { code in
                            if let code { store.anchorCode = code }
                        }
                    }
                }
            }
        case .practice:
            practicePage
        case .plan:
            planPage
        case .commit:
            commitPage
        }
    }

    private var hookPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            Wordmark(size: 32)
            page(String(localized: "How long does it take you to get out of bed?"),
                 String(localized: "Footfall times every morning, from the first ring to your feet on the floor, and helps you bring that number down."))
            Card {
                VStack(alignment: .leading, spacing: 6) {
                    Text("FEET ON THE FLOOR IN").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                    Text("2:10").font(Theme.numeral(56)).foregroundStyle(Theme.ink)
                    Text("38 seconds faster than your usual 2:48.")
                        .font(Theme.body).foregroundStyle(Theme.inkDim)
                    Text("An example of a morning in Footfall.")
                        .font(.footnote).foregroundStyle(Theme.inkDim.opacity(0.7))
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var costPage: some View {
        let minutes = profile.minutesToUp ?? 0
        let hours = MorningMath.hoursPerYear(minutesPerMorning: minutes)
        let days = MorningMath.daysPerYear(minutesPerMorning: minutes)
        return VStack(alignment: .leading, spacing: 16) {
            Text("WHAT IT ADDS UP TO").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text("\(hours) hours").font(Theme.numeral(64)).foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Text("a year between the alarm and your feet on the floor.")
                .font(Theme.title).foregroundStyle(Theme.ink)
            if days >= 1 {
                Text("That is more than \(days) full days.").font(Theme.body).foregroundStyle(Theme.inkDim)
            }
            Text("Estimated from your answer: \(MorningMath.label(forMinutes: minutes) ?? "\(minutes) minutes") a morning.")
                .font(.footnote).foregroundStyle(Theme.inkDim)
            if !profile.failureMode.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("YOU SAID").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                        Text("“\(profile.failureMode)”").font(Theme.body).foregroundStyle(Theme.ink)
                        Text(answerToFailure).font(Theme.body).foregroundStyle(Theme.inkDim)
                    }
                }
            }
        }
    }

    private var targetPage: some View {
        let minutes = profile.minutesToUp ?? 10
        let recommended = MorningMath.recommendedTarget(forMinutes: minutes)
        return VStack(alignment: .leading, spacing: 12) {
            page(String(localized: "Set your target"),
                 String(localized: "From the first ring to your feet on the floor. You can change it later in Settings."))
            ForEach(MorningMath.targets(forMinutes: minutes), id: \.self) { seconds in
                let back = MorningMath.hoursBack(currentMinutes: minutes, targetSeconds: seconds)
                let detail = seconds == recommended
                    ? String(localized: "Gives back about \(back) hours a year · Recommended")
                    : String(localized: "Gives back about \(back) hours a year")
                optionCard(title: FloorTimes.spoken(seconds), detail: detail, symbol: "stopwatch",
                           selected: profile.targetSeconds == seconds) { profile.targetSeconds = seconds }
            }
        }
    }

    private var practicePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            page(String(localized: "Try it once"),
                 String(localized: "This is tomorrow morning, awake. The clock runs until your mission is done."))
            if let practiceSeconds {
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("FEET ON THE FLOOR IN").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                        Text(FloorTimes.clock(practiceSeconds)).font(Theme.numeral(56)).foregroundStyle(Theme.ink)
                            .accessibilityLabel(FloorTimes.spoken(practiceSeconds))
                        Text("That was awake. Tomorrow the clock starts at the first ring, half asleep. That is what your \(FloorTimes.clock(target)) target is for.")
                            .font(.footnote).foregroundStyle(Theme.inkDim)
                    }
                }
                Button("Run it again") { showPractice = true }
                    .font(Theme.label).foregroundStyle(Theme.sun).frame(minHeight: 44)
            } else {
                Card {
                    HStack(spacing: 14) {
                        Image(systemName: draft.mission.symbol).font(.title2).foregroundStyle(Theme.sun)
                            .accessibilityHidden(true)
                        Text(practiceDetail).font(.subheadline).foregroundStyle(Theme.inkDim)
                    }
                }
            }
        }
    }

    private var planPage: some View {
        let back = MorningMath.hoursBack(currentMinutes: profile.minutesToUp ?? 0, targetSeconds: target)
        return VStack(alignment: .leading, spacing: 14) {
            Text("YOUR PLAN").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text(draft.timeText).font(Theme.numeral(72)).foregroundStyle(Theme.ink)
            Text(scheduleText).font(Theme.body).foregroundStyle(Theme.inkDim)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    planRow("target", String(localized: "Goal"), profile.goal)
                    planRow("stopwatch", String(localized: "Target"), FloorTimes.clock(target))
                    planRow(draft.mission.symbol, String(localized: "Mission"), draft.mission.title)
                    planRow("speaker.wave.2", String(localized: "Sound"), draft.sound.title)
                    planRow("arrow.counterclockwise", String(localized: "Wake check"), String(localized: "5 minutes after"))
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("HOW A MORNING GOES").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    morningStep(1, String(localized: "It rings through Silent and Focus, like the Clock app."))
                    morningStep(2, String(localized: "Stop opens your mission. The clock has been running since the first ring."))
                    morningStep(3, String(localized: "Mission done: you see your time against your target."))
                }
            }
            if back > 0 {
                Text("Reaching \(FloorTimes.clock(target)) gives back about \(back) hours a year, estimated from your answer.")
                    .font(.footnote).foregroundStyle(Theme.inkDim)
            }
        }
    }

    private var commitPage: some View {
        let first = draft.nextFire()
        return VStack(alignment: .leading, spacing: 16) {
            Text("ONE PROMISE").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text(first.map { "\($0.formatted(.dateTime.weekday(.wide))), \(draft.timeText)" } ?? draft.timeText)
                .font(Theme.numeral(40)).foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text("On my feet within \(FloorTimes.spoken(target)) of the first ring.")
                .font(Theme.title).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Hold the button to commit. Footfall keeps the time every morning and shows it to you.")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
            if permissionDenied {
                Text("Alarm permission is off. Turn it on for Footfall in Settings, then hold again.")
                    .font(Theme.body).foregroundStyle(Theme.warning)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(Theme.label).foregroundStyle(Theme.sun).frame(minHeight: 44)
            }
        }
    }

    // MARK: Building blocks

    private var target: Int { profile.targetSeconds ?? MorningMath.recommendedTarget(forMinutes: profile.minutesToUp ?? 10) }

    private var scheduleText: String {
        if draft.weekdays.count == 7 { return String(localized: "Every day") }
        if draft.weekdays == [2, 3, 4, 5, 6] { return String(localized: "Weekdays") }
        return String(localized: "Selected days")
    }

    private var answerToFailure: String {
        switch profile.failureMode {
        case failures[0]: return String(localized: "The alarm only stops when your mission is done, away from the bed.")
        case failures[1]: return String(localized: "There is no snooze button. Stop opens the mission.")
        case failures[2]: return String(localized: "The clock keeps running until your feet are on the floor, and you see the time.")
        default: return String(localized: "Until the mission is done, it rings again every 3 minutes for half an hour.")
        }
    }

    private func page(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.title).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle).font(Theme.body).foregroundStyle(Theme.inkDim)
        }
    }

    private func choices(_ title: String, options: [String], selected: String,
                         pick: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.title).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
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
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(Theme.ink)
                    if let detail {
                        Text(detail).font(.subheadline).foregroundStyle(Theme.inkDim)
                    }
                }
                // A button label centres wrapped lines unless told otherwise.
                .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.sun : Theme.inkDim)
                    .accessibilityHidden(true)
            }
            .padding(18)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(selected ? Theme.sun : Theme.line, lineWidth: selected ? 1.5 : 1))
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func planRow(_ symbol: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.sun).frame(width: 24)
                .accessibilityHidden(true)
            Text(label).foregroundStyle(Theme.inkDim)
            Spacer()
            Text(value).foregroundStyle(Theme.ink).multilineTextAlignment(.trailing)
        }
        .font(Theme.body)
        .accessibilityElement(children: .combine)
    }

    private func morningStep(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(Theme.label).foregroundStyle(Theme.night)
                .frame(width: 22, height: 22).background(Theme.sun).clipShape(Circle())
                .accessibilityHidden(true)
            Text(text).font(Theme.body).foregroundStyle(Theme.ink)
        }
    }

    /// Mission advice follows from the stated failure mode.
    private var recommendation: String {
        switch profile.failureMode {
        case failures[0], failures[2]:
            return String(localized: "You said you stay in bed after the alarm. Walking gets you out of it with no setup. The anchor is the strictest.")
        default:
            return String(localized: "This is what stands between you and silence. Walking needs no setup.")
        }
    }

    private var practiceDetail: String {
        switch draft.mission {
        case .steps: return String(localized: "Walk \(StepMission.wakeCheckTarget) steps. Takes about ten seconds.")
        case .anchor: return String(localized: "Scan your anchor once more.")
        case .light: return String(localized: "Point the camera at a light that is on.")
        case .photo, .math: return String(localized: "Solve one sum.")
        }
    }

    // MARK: Flow

    private var buttonTitle: LocalizedStringKey {
        switch step {
        case .hook: return "Start"
        case .cost: return "Set a target"
        case .practice: return practiceSeconds == nil ? "Start the practice run" : "Continue"
        case .plan: return "Looks right"
        default: return "Continue"
        }
    }

    /// Single-choice pages move on when an option is tapped. Their button only shows
    /// once there is an answer, for someone who came back to the page.
    private var showsContinue: Bool {
        switch step {
        case .minutes, .failure, .goal: return canContinue
        default: return true
        }
    }

    private var canContinue: Bool {
        switch step {
        case .minutes: return profile.minutesToUp != nil
        case .failure: return !profile.failureMode.isEmpty
        case .goal: return !profile.goal.isEmpty
        case .target: return profile.targetSeconds != nil
        case .anchor: return store.anchorCode != nil
        default: return true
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

    private func back() {
        var previous = step.rawValue - 1
        if Step(rawValue: previous) == .anchor && draft.mission != .anchor { previous -= 1 }
        step = Step(rawValue: previous) ?? .hook
    }

    private func next() {
        switch step {
        case .cost:
            if profile.targetSeconds == nil {
                profile.targetSeconds = MorningMath.recommendedTarget(forMinutes: profile.minutesToUp ?? 10)
            }
            step = .target
        case .time:
            let c = Calendar.current.dateComponents([.hour, .minute], from: wake)
            draft.hour = c.hour ?? 7
            draft.minute = c.minute ?? 0
            draft.weekdays = everyDay ? Set(1...7) : [2, 3, 4, 5, 6]
            // People who sleep through alarms start on the loudest tone. It can be changed per alarm.
            draft.tone = profile.failureMode == failures[3] ? .siren : .standard
            step = .mission
        case .practice where practiceSeconds == nil:
            showPractice = true
        case .mission:
            if draft.mission == .steps { StepSensor.requestAccess() }
            if draft.mission == .light { LightMeter.requestAccess() }
            step = draft.mission == .anchor ? .anchor : .practice
        case .commit:
            commit()
        default:
            step = Step(rawValue: step.rawValue + 1) ?? .commit
        }
    }

    private func commit() {
        guard !committing else { return }
        committing = true
        Task {
            defer { committing = false }
            let ok = await AlarmScheduler.requestAuthorization()
            guard ok else {
                permissionDenied = true
                return
            }
            // Not scheduled yet: alarms are armed only after the subscription starts (see RootView).
            store.profile = profile
            store.alarms = [draft]
            store.onboarded = true
        }
    }
}

/// Press and hold to commit. VoiceOver users get a single action instead of a hold.
struct HoldButton: View {
    let title: LocalizedStringKey
    var enabled = true
    let onComplete: () -> Void
    private let duration = 1.2
    @State private var progress: CGFloat = 0
    @State private var completed = false
    @State private var fired = 0

    var body: some View {
        ZStack {
            // Full colour from the start, so it never reads as disabled. Holding fills it with dawn.
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(enabled ? Theme.sun : Theme.surface)
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.dawn)
                    .frame(width: geo.size.width * progress)
            }
            Label(title, systemImage: "hand.tap.fill")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(enabled ? Theme.night : Theme.inkDim)
        }
        .frame(height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: duration, maximumDistance: 60) {
            guard enabled else { return }
            finish()
        } onPressingChanged: { pressing in
            guard enabled, !completed else { return }
            if pressing {
                withAnimation(.linear(duration: duration)) { progress = 1 }
            } else {
                withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
            }
        }
        .sensoryFeedback(.success, trigger: fired)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Press and hold.")
        .accessibilityAction {
            guard enabled else { return }
            finish()
        }
    }

    private func finish() {
        completed = true
        progress = 1
        fired += 1
        onComplete()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            completed = false
            withAnimation(.easeOut(duration: 0.3)) { progress = 0 }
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
                FloorClockHeader(start: start, label: String(localized: "PRACTICE RUN"))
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
