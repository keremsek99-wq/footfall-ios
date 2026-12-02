import CoreMotion
import SwiftUI
import StoreKit
import UprightCore

/// Full-screen, no close button. The only way out is finishing the mission.
/// On success the screen turns from night to dawn: the one light moment in the app.
struct MissionView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let alarm: AlarmItem
    @State private var done = false
    @State private var chain: MissionChain?

    var body: some View {
        ZStack {
            (done ? Theme.dawn : Theme.night).ignoresSafeArea()
            if done {
                success
            } else if let current = chain?.current {
                VStack(spacing: 0) {
                    if (chain?.steps.count ?? 0) > 1 {
                        Text(chain?.positionLabel ?? "")
                            .font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                            .padding(.top, 18)
                            .accessibilityLabel("Mission \(chain?.positionLabel ?? "")")
                    }
                    step(current)
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: done)
        .onAppear(perform: prepare)
        .interactiveDismissDisabled()
        .accessibilityAddTraits(.isModal)
        .accessibilityHint(done ? "The morning is counted." : "There is no close button. The alarm ends when the mission is finished.")
        .preferredColorScheme(done ? .light : .dark)
    }

    private var success: some View {
        VStack(spacing: 16) {
            Spacer()
            Image("DawnMark")
                .resizable()
                .scaledToFit()
                .frame(width: 148)
                .accessibilityLabel("Dawn mark")
            Text("You're up.").font(Theme.title).foregroundStyle(Theme.dawnInk)
                .accessibilityAddTraits(.isHeader)
            Text("Day \(store.streak)").font(Theme.numeral(56)).foregroundStyle(Theme.dawnInk)
                .accessibilityLabel("Day \(store.streak)")
            if alarm.wakeCheck && store.wakeCheck != nil {
                Text("Wake check in 5 minutes. Stay on your feet.")
                    .font(Theme.body).foregroundStyle(Theme.dawnInk.opacity(0.6))
            }
            Spacer()
            PrimaryButton(title: "Start the day") {
                // Ask for a rating only after the product has worked three mornings in a row.
                // The system decides whether the sheet is actually shown.
                if store.streak >= 3 && !store.reviewRequested {
                    store.reviewRequested = true
                    requestReview()
                }
                store.activeMissionAlarmID = nil
            }
        }
        .padding(24)
    }

    private func prepare() {
        guard chain == nil else { return }
        chain = MissionChain(recipe: alarm.recipe) { id in
            switch id {
            case .math, .memory:
                return true
            case .anchor:
                return store.anchorCode != nil
            case .commitment:
                return CommitmentMatch.isUsable(alarm.commitment)
            case .photo:
                return alarm.spotPhoto != nil
            case .steps:
                return CMPedometer.isStepCountingAvailable()
                    && CMPedometer.authorizationStatus() != .denied
                    && CMPedometer.authorizationStatus() != .restricted
            case .steady:
                return CMMotionManager().isDeviceMotionAvailable
            }
        }
    }

    @ViewBuilder
    private func step(_ current: MissionID) -> some View {
        switch current {
        case .anchor:
            if let code = store.anchorCode {
                AnchorScanView(mode: .verify(expected: code)) { _ in advance() }
            } else {
                MathMissionView(difficulty: alarm.difficulty, onSolved: advance)
            }
        case .math:
            MathMissionView(difficulty: alarm.difficulty, onSolved: advance)
        case .steps:
            StepMissionView(difficulty: alarm.difficulty, onDone: advance, onUnavailable: dropSensor)
        case .steady:
            SteadyMissionView(difficulty: alarm.difficulty, onDone: advance, onUnavailable: dropSensor)
        case .memory:
            MemoryMissionView(difficulty: alarm.difficulty, onDone: advance)
        case .commitment:
            CommitmentMissionView(expected: alarm.commitment, onDone: advance, onUnavailable: dropSensor)
        case .photo:
            if let photo = alarm.spotPhoto {
                PhotoMissionView(reference: photo, difficulty: alarm.difficulty, onDone: advance, onUnavailable: dropSensor)
            } else {
                MathMissionView(difficulty: alarm.difficulty, onSolved: advance)
            }
        }
    }

    private func advance() {
        chain?.finishCurrent()
        if chain?.isComplete == true { complete() }
    }

    private func dropSensor() {
        chain?.sensorUnavailable()
    }

    private func complete() {
        guard !done else { return }
        done = true
        store.recordSuccess()
        Task {
            // If a wake check was pending, this mission was triggered by (or pre-empts) it:
            // settle it and do not start another one.
            let settlesWakeCheck = store.wakeCheck != nil
            if let pending = store.wakeCheck {
                AlarmScheduler.cancel(id: pending.alarmID)
                store.wakeCheck = nil
            }
            let updated = await AlarmScheduler.missionCompleted(for: alarm)
            if let i = store.alarms.firstIndex(where: { $0.id == updated.id }) {
                store.alarms[i] = updated
            }
            if alarm.wakeCheck && !settlesWakeCheck {
                store.wakeCheck = await AlarmScheduler.scheduleWakeCheck(for: updated)
            }
        }
    }
}

struct MathMissionView: View {
    var difficulty: MissionDifficulty = .steady
    let onSolved: () -> Void
    @State private var a: Int
    @State private var b: Int
    @State private var answer = ""
    @State private var solved = 0
    @State private var wrong = false
    private let needed = 3

    init(difficulty: MissionDifficulty = .steady, onSolved: @escaping () -> Void) {
        self.difficulty = difficulty
        self.onSolved = onSolved
        let span = Self.span(difficulty)
        _a = State(initialValue: Int.random(in: span))
        _b = State(initialValue: Int.random(in: span))
    }

    private static func span(_ difficulty: MissionDifficulty) -> ClosedRange<Int> {
        switch difficulty {
        case .light: return 6...18
        case .steady: return 12...49
        case .hard: return 28...79
        }
    }

    var body: some View {
        VStack(spacing: 28) {
            Text("\(solved) / \(needed)").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                .accessibilityLabel("\(solved) of \(needed) solved")
            Text("\(a) + \(b)").font(Theme.numeral(72)).foregroundStyle(Theme.ink)
                .accessibilityLabel("\(a) plus \(b)")
            TextField("Answer", text: $answer)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(Theme.numeral(44))
                .foregroundStyle(wrong ? Theme.sun : Theme.ink)
                .padding().background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityLabel("Answer")
                .accessibilityHint(wrong ? "That answer is wrong." : "Type the sum.")
            PrimaryButton(title: "Check", enabled: !answer.isEmpty, action: check)
            Spacer()
        }
        .padding(24)
    }

    private func check() {
        if Int(answer) == a + b {
            solved += 1
            wrong = false
            if solved >= needed { onSolved(); return }
            let span = Self.span(difficulty)
            a = Int.random(in: span)
            b = Int.random(in: span)
        } else {
            wrong = true
            AccessibilityNotification.Announcement("Wrong answer.").post()
        }
        answer = ""
    }
}
