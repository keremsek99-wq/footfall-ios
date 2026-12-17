import AlarmKit
import AVFoundation
import CoreMotion
import SwiftUI
import UIKit
import UprightCore

/// Five steps, from the product spec: try it, set the time, pick what gets you up,
/// allow what it needs, and promise. The paywall follows (see RootView).
/// The first step is the product itself: ten steps and the sun comes up, timed.
/// No questionnaire, no invented statistics, no testimonials.
struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    private enum Step: Int, CaseIterable {
        case trial, time, ritual, permissions, commit
    }

    @State private var step: Step = .trial
    @State private var profile = UserProfile()
    @State private var draft = AlarmItem()
    @State private var wake = Calendar.current.date(from: DateComponents(hour: 7, minute: 0)) ?? .now
    /// Every day is the default: a steady wake time is the habit research supports most.
    @State private var everyDay = true
    /// Seconds the try-out took. Nil until it is done.
    @State private var trialSeconds: Int?
    @State private var showScanner = false
    @StateObject private var tagReader = TagReader()
    @State private var permissions = Permissions()
    @State private var asking = false
    @State private var committing = false

    /// Sample alarm length, used until the person sets one in Settings.
    private static let defaultTarget = 120

    init() {}

    #if DEBUG
    /// Opens on one step with sample answers. Only the screenshot mode uses it.
    init(demoStep: Int, profile: UserProfile, draft: AlarmItem? = nil) {
        _step = State(initialValue: Step(rawValue: demoStep) ?? .trial)
        _profile = State(initialValue: profile)
        if let draft { _draft = State(initialValue: draft) }
        if demoStep > 0 { _trialSeconds = State(initialValue: 9) }
    }
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                if step != .trial {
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
            .frame(minHeight: 44)
            ScrollView { content.frame(maxWidth: .infinity, alignment: .leading) }
                .scrollBounceBehavior(.basedOnSize)
            footer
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
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings: read the permissions again.
            if phase == .active { permissions.refresh(mission: draft.mission) }
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .trial: trialPage
        case .time: timePage
        case .ritual: ritualPage
        case .permissions: permissionsPage
        case .commit: commitPage
        }
    }

    @ViewBuilder private var footer: some View {
        switch step {
        case .trial:
            PrimaryButton(title: "Continue", enabled: trialSeconds != nil, action: next)
            if trialSeconds == nil {
                Button("Skip the try-out") { next() }
                    .font(Theme.label).foregroundStyle(Theme.inkDim)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        case .permissions:
            if permissions.alarm == .granted {
                PrimaryButton(title: "Continue", action: next)
            } else if permissions.alarm == .denied {
                PrimaryButton(title: "Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } else {
                PrimaryButton(title: asking ? "…" : "Allow", enabled: !asking, action: askPermissions)
            }
        case .commit:
            VStack(spacing: 10) {
                HoldButton(title: "Hold to promise", enabled: !committing, onComplete: commit)
                Text("Holding arms this alarm. Then the plans; one alarm is always free.")
                    .font(.footnote).foregroundStyle(Theme.inkDim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        default:
            PrimaryButton(title: "Continue", enabled: canContinue, action: next)
        }
    }

    // MARK: 1. Try it

    private var trialPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Meet the opponent first. After the try-out he is flat on the floor.
            HStack(alignment: .bottom, spacing: 4) {
                Yorgan(mood: trialSeconds == nil ? .sweet : .deflated, width: 150)
                SpeechBubble(text: trialSeconds == nil ? "Five more minutes? I'll keep you warm forever." : "Fine. You win. This time.",
                             maxWidth: 180)
            }
            Text("MEET YORGAN").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text("Your bed wants you back.")
                .font(Theme.display(34)).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Every morning it's you against Yorgan. The alarm stops only when your feet are on the floor. Try it now: walk ten steps.")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
            TryOut { seconds in trialSeconds = seconds }
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: 2. Time

    private var timePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            page(String(localized: "When does round one start?"),
                 String(localized: "The time you need to be up. You can add more alarms later."))
            Card {
                DatePicker("", selection: $wake, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
            }
            Picker("Days", selection: $everyDay) {
                Text("Every day").tag(true)
                Text("Weekdays").tag(false)
            }
            .pickerStyle(.segmented)
            Label("Research favours the same wake time every day, weekends included. It makes mornings easier to keep.",
                  systemImage: "info.circle")
                .font(.footnote).foregroundStyle(Theme.inkDim)
            upTimeQuestion.padding(.top, 8)
            yorganSays(timeLine, mood: profile.minutesToUp == nil ? .plotting : .sweet)
        }
    }

    private var timeLine: LocalizedStringKey {
        guard let minutes = profile.minutesToUp else { return "That early? Bold of you." }
        return minutes < 5 ? "Under five? We'll see about that." : "That long? I like you already."
    }

    /// Yorgan in the corner, commenting. Decorative: the page says everything he does, plainly.
    private func yorganSays(_ line: LocalizedStringKey, mood: Yorgan.Mood) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            Spacer(minLength: 0)
            SpeechBubble(text: line, tail: .trailing, maxWidth: 200)
            Yorgan(mood: mood, width: 100)
        }
        .padding(.top, 8)
    }

    /// One optional tap. The plans page turns it into "From 5–15 minutes to 2:00".
    private var upTimeQuestion: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How long does getting up take now?").font(.headline).foregroundStyle(Theme.ink)
            Text("From the first ring to your feet on the floor.")
                .font(.footnote).foregroundStyle(Theme.inkDim)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(MorningMath.answers, id: \.minutes) { answer in
                    let on = profile.minutesToUp == answer.minutes
                    Button { profile.minutesToUp = on ? nil : answer.minutes } label: {
                        Text(answer.label).font(.subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity).frame(minHeight: 44)
                            .foregroundStyle(on ? Theme.sun : Theme.ink)
                            .background(on ? Theme.sun.opacity(0.14) : Theme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(on ? Theme.sun : Theme.line, lineWidth: on ? 1.5 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    // MARK: 3. What gets you up

    private var ritualPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            page(String(localized: "What gets you up?"),
                 String(localized: "The alarm ends when this is done. Walking needs no setup. The anchor is the strictest."))
            ForEach(MissionKind.starter) { kind in
                optionCard(title: kind.title, detail: kind.detail, symbol: kind.symbol,
                           selected: draft.mission == kind) { draft.mission = kind }
            }
            if draft.mission == .anchor {
                anchorSetup.padding(.top, 8)
            }
            yorganSays(YorganLine.choice(draft.mission), mood: YorganLine.choiceMood(draft.mission))
        }
    }

    private var anchorSetup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("YOUR ANCHOR").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text("Something that lives far from your bed. Tomorrow you scan it again to end the alarm.")
                .font(.footnote).foregroundStyle(Theme.inkDim)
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
    }

    // MARK: 4. Permissions

    private var permissionsPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            page(String(localized: "Yorgan hates this part."),
                 String(localized: "iOS asks once. Without the alarm permission Yorgan cannot wake you."))
            permissionRow(
                symbol: "alarm.fill",
                title: String(localized: "Alarms"),
                detail: String(localized: "Rings through Silent and Focus, like the Clock app."),
                state: permissions.alarm
            )
            if let need = Permissions.missionNeed(draft.mission) {
                permissionRow(
                    symbol: need.symbol,
                    title: need.title,
                    detail: need.detail,
                    state: permissions.mission
                )
            }
            if permissions.alarm == .denied {
                Label("Alarm permission is off. Turn it on for Yorgan in Settings, then come back.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.body).foregroundStyle(Theme.warning)
            }
            yorganSays("Not the loud one. Anything but the loud one.", mood: .sulk)
        }
        .onAppear { permissions.refresh(mission: draft.mission) }
    }

    private func permissionRow(symbol: String, title: String, detail: String, state: Permissions.State) -> some View {
        Card {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.title2).foregroundStyle(Theme.sun).frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(Theme.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Theme.inkDim)
                }
                Spacer()
                switch state {
                case .granted:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.sun)
                        .accessibilityLabel("Allowed")
                case .denied:
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                        .accessibilityLabel("Not allowed")
                case .notAsked:
                    Image(systemName: "circle").foregroundStyle(Theme.inkDim)
                        .accessibilityLabel("Not asked yet")
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: 5. Promise

    private var commitPage: some View {
        let first = draft.nextFire()
        let target = profile.targetSeconds ?? Self.defaultTarget
        return VStack(alignment: .leading, spacing: 16) {
            Text("ONE PROMISE").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            // French and Spanish write weekdays in lower case; this one starts a heading.
            Text(first.map { "\($0.formatted(.dateTime.weekday(.wide)).capitalizedFirst), \(draft.timeText)" } ?? draft.timeText)
                .font(Theme.numeral(40)).foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text("On my feet within \(FloorTimes.spoken(target)) of the first ring.")
                .font(Theme.title).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    planRow("calendar", String(localized: "Days"), scheduleText)
                    planRow(draft.mission.symbol, String(localized: "Mission"), draft.mission.title)
                    planRow("speaker.wave.2", String(localized: "Sound"), draft.sound.title)
                    planRow("arrow.counterclockwise", String(localized: "Wake check"), String(localized: "5 minutes after"))
                }
            }
            if let trialSeconds {
                Text("Your try-out took \(FloorTimes.spoken(trialSeconds)), awake. Tomorrow the clock starts at the first ring.")
                    .font(.footnote).foregroundStyle(Theme.inkDim)
            }
            if permissions.alarm == .denied {
                Label("Alarm permission is off. Turn it on for Yorgan in Settings, then hold again.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.body).foregroundStyle(Theme.warning)
            }
            yorganSays("Wait. You're serious about this?", mood: .nervous)
        }
    }

    // MARK: Building blocks

    private var scheduleText: String {
        if draft.weekdays.count == 7 { return String(localized: "Every day") }
        if draft.weekdays == [2, 3, 4, 5, 6] { return String(localized: "Weekdays") }
        return String(localized: "Selected days")
    }

    private func page(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.title).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle).font(Theme.body).foregroundStyle(Theme.inkDim)
        }
    }

    private func optionCard(title: String, detail: String?, symbol: String?, selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let symbol {
                    Image(systemName: symbol).font(.title2).foregroundStyle(Theme.sun)
                        .frame(width: 30)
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

    // MARK: Flow

    private var canContinue: Bool {
        switch step {
        case .ritual: return draft.mission != .anchor || store.anchorCode != nil
        default: return true
        }
    }

    private func back() {
        step = Step(rawValue: step.rawValue - 1) ?? .trial
    }

    private func next() {
        switch step {
        case .time:
            let c = Calendar.current.dateComponents([.hour, .minute], from: wake)
            draft.hour = c.hour ?? 7
            draft.minute = c.minute ?? 0
            draft.weekdays = everyDay ? Set(1...7) : [2, 3, 4, 5, 6]
            if draft.tone == nil { draft.tone = .standard }
            step = .ritual
        case .commit:
            commit()
        default:
            step = Step(rawValue: step.rawValue + 1) ?? .commit
        }
    }

    private func askPermissions() {
        guard !asking else { return }
        asking = true
        Task {
            defer { asking = false }
            _ = await AlarmScheduler.requestAuthorization()
            await Permissions.requestMission(draft.mission)
            permissions.refresh(mission: draft.mission)
        }
    }

    private func commit() {
        guard !committing else { return }
        committing = true
        Task {
            defer { committing = false }
            let ok = await AlarmScheduler.requestAuthorization()
            guard ok else {
                permissions.refresh(mission: draft.mission)
                return
            }
            if profile.targetSeconds == nil { profile.targetSeconds = Self.defaultTarget }
            store.profile = profile
            // Armed now: one alarm is free, with or without a plan (see FreeTier).
            let result = await AlarmScheduler.sync(draft)
            store.alarms = [result.persist ? result.item : draft]
            if !result.persist { store.scheduleNotice = result.notice }
            store.onboarded = true
        }
    }
}

/// What the chosen mission needs from iOS, and where each permission stands.
struct Permissions: Equatable {
    enum State: Equatable { case notAsked, granted, denied }

    struct Need {
        let symbol: String
        let title: String
        let detail: String
    }

    var alarm: State = .notAsked
    /// Nil when the mission needs nothing.
    var mission: State = .notAsked

    static func missionNeed(_ mission: MissionKind) -> Need? {
        switch mission {
        case .steps:
            return Need(symbol: "figure.walk", title: String(localized: "Motion"),
                        detail: String(localized: "A second step counter, more accurate on long walks. Steps stay on this phone."))
        case .light:
            return Need(symbol: "camera.fill", title: String(localized: "Camera"),
                        detail: String(localized: "Checks that the room is lit. Nothing is recorded."))
        case .photo:
            return Need(symbol: "camera.fill", title: String(localized: "Camera"),
                        detail: String(localized: "Matches the photo of your spot. Nothing is uploaded."))
        case .anchor, .math:
            return nil
        }
    }

    @MainActor
    mutating func refresh(mission: MissionKind) {
        alarm = {
            switch AlarmScheduler.permission {
            case .authorized: return .granted
            case .denied: return .denied
            default: return .notAsked
            }
        }()
        switch mission {
        case .steps:
            switch CMPedometer.authorizationStatus() {
            case .authorized: self.mission = .granted
            case .denied, .restricted: self.mission = .denied
            default: self.mission = .notAsked
            }
        case .light, .photo:
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: self.mission = .granted
            case .denied, .restricted: self.mission = .denied
            default: self.mission = .notAsked
            }
        case .anchor, .math:
            self.mission = .granted
        }
    }

    /// Asks for what the mission uses. A refusal is not fatal: the mission falls back to sums.
    @MainActor
    static func requestMission(_ mission: MissionKind) async {
        switch mission {
        case .steps:
            await StepSensor.requestAccessAndWait()
        case .light, .photo:
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .video)
            }
        case .anchor, .math:
            break
        }
    }
}

/// The first screen's try-out: ten steps raise the sun. Timed from the first step.
/// Where the phone cannot count steps, holding a button raises it instead.
private struct TryOut: View {
    let onDone: (Int) -> Void
    @StateObject private var counter = StepCounter(target: StepMission.wakeCheckTarget)
    @State private var start: Date?
    @State private var seconds: Int?
    @State private var canCount = TryOut.countsSteps
    @State private var held = false

    /// The simulator has no motion sensors; screenshots still show the walking state.
    static var countsSteps: Bool {
        #if DEBUG
        if ScreenshotMode.active { return true }
        #endif
        return StepSensor.usable
    }

    private var progress: Double {
        if seconds != nil || held { return 1 }
        return Double(counter.mission.count) / Double(counter.mission.target)
    }

    var body: some View {
        VStack(spacing: 16) {
            EscapeTrack(progress: progress, count: seconds != nil || held ? counter.mission.target : counter.mission.count,
                        target: counter.mission.target, showsCount: false)
                .padding(.top, 8)
            if let seconds {
                VStack(spacing: 4) {
                    Text(FloorTimes.clock(seconds)).font(Theme.numeral(56)).foregroundStyle(Theme.ink)
                        .accessibilityLabel(FloorTimes.spoken(seconds))
                    Text("That is your time to floor. Yorgan measures it every morning, from the first ring.")
                        .font(Theme.body).foregroundStyle(Theme.inkDim)
                        .multilineTextAlignment(.center)
                }
            } else if canCount {
                Text("\(counter.mission.count) of \(counter.mission.target) steps")
                    .font(Theme.title).foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .accessibilityAddTraits(.updatesFrequently)
                Text("Stand up and walk. Phone in your hand.")
                    .font(Theme.body).foregroundStyle(Theme.inkDim)
            } else {
                HoldButton(title: "Hold to beat Yorgan") {
                    held = true
                    finish()
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: counter.mission.count)
        .onAppear {
            start = .now
            guard canCount else { return }
            counter.start(onDone: finish, onUnavailable: { canCount = false })
        }
        .onDisappear { counter.stop() }
    }

    private func finish() {
        guard seconds == nil else { return }
        let taken = max(1, Int(Date.now.timeIntervalSince(start ?? .now).rounded()))
        seconds = taken
        // The same ending as a real morning. A hold already played the step.
        MorningSound.playResolve()
        if !held { MorningHaptics.footfall() }
        onDone(taken)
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
                MorningHaptics.beginHold(duration: duration)
                withAnimation(.linear(duration: duration)) { progress = 1 }
            } else {
                MorningHaptics.endHold()
                withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
            }
        }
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
        // The hum stops and the step lands, as at the end of a mission.
        MorningHaptics.endHold()
        MorningHaptics.footfall()
        onComplete()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            completed = false
            withAnimation(.easeOut(duration: 0.3)) { progress = 0 }
        }
    }
}

