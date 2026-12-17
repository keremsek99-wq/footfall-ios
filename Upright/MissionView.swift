import SwiftUI
import StoreKit
import UIKit
import UprightCore

/// Full-screen, no close button. The only way out is finishing the mission.
/// A clock runs from the time the alarm was due. On success the screen turns from
/// night to dawn and shows that time: the number the app is about.
struct MissionView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let alarm: AlarmItem
    @State private var done = false
    @State private var start: Date
    @State private var shareImage: Image?
    @State private var nextRing: Date?
    /// Drives the last part of the sunrise on the dawn screen.
    @State private var risen = false
    /// What Yorgan dropped this morning, if the win found something new.
    @State private var foundItem: Int?

    /// `showResult` opens on the dawn screen. Only the screenshot mode uses it.
    init(alarm: AlarmItem, showResult: Bool = false) {
        self.alarm = alarm
        _done = State(initialValue: showResult)
        _foundItem = State(initialValue: showResult ? 7 : nil)
        let now = Date.now
        let fire = MorningDebt.lastFire(
            hour: alarm.hour,
            minute: alarm.minute,
            weekdays: alarm.weekdays,
            now: now,
            calendar: .current
        )
        _start = State(initialValue: FloorTimes.start(
            firedAt: fire,
            openedAt: AppStore.shared.activeMissionSince,
            now: now
        ))
    }

    var body: some View {
        ZStack {
            (done ? Theme.dawn : Theme.night).ignoresSafeArea()
            if done {
                success
            } else {
                VStack(spacing: 0) {
                    FloorClockHeader(start: start, round: String(localized: "ROUND \(store.wins + 1) · \(alarm.mission.roundName)"))
                    if let nextRing {
                        NextRingLine(at: nextRing)
                    }
                    MissionProof(mission: alarm.mission, alarmID: alarm.id, onDone: complete)
                }
                .task {
                    // The backups are the pressure now that "Start mission" silences the alarm.
                    while !Task.isCancelled && !done {
                        nextRing = AlarmScheduler.nextRing(for: alarm)
                        try? await Task.sleep(for: .seconds(10))
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: done)
        .interactiveDismissDisabled()
        .accessibilityAddTraits(.isModal)
        .accessibilityHint(done ? "The morning is counted." : "There is no close button. The alarm ends when the mission is finished.")
        .preferredColorScheme(done ? .light : .dark)
    }

    private var success: some View {
        let calendar = Calendar.current
        let today = FloorTimes.today(store.floorTimes, now: .now, calendar: calendar)
        let usual = FloorTimes.usual(store.floorTimes, now: .now, calendar: calendar)
        return VStack(spacing: 12) {
            ScrollView {
                VStack(spacing: 12) {
                    Yorgan(mood: .deflated, width: 180)
                        .onAppear { risen = true }
                    Text(store.streak > 1 ? "Yorgan lost. Again." : "Yorgan lost.")
                        .font(Theme.display(34)).foregroundStyle(Theme.dawnInk)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text("FEET ON THE FLOOR IN").font(Theme.label).kerning(2)
                        .foregroundStyle(Theme.dawnInk.opacity(0.6))
                    if let today {
                        Text(FloorTimes.clock(today.seconds)).font(Theme.numeral(84)).foregroundStyle(Theme.dawnInk)
                            .minimumScaleFactor(0.6).lineLimit(1)
                            .accessibilityLabel(FloorTimes.spoken(today.seconds))
                            .accessibilityAddTraits(.isHeader)
                        Text(FloorVerdict.lines(today: today.seconds, usual: usual, target: store.profile.targetSeconds)
                                .joined(separator: "\n"))
                            .font(Theme.body).foregroundStyle(Theme.dawnInk.opacity(0.75))
                            .multilineTextAlignment(.center)
                    } else {
                        Text("You're up.").font(Theme.title).foregroundStyle(Theme.dawnInk)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text("Day \(store.streak)").font(Theme.label).kerning(1)
                        .foregroundStyle(Theme.dawnInk.opacity(0.6)).padding(.top, 4)
                    if let foundItem {
                        FoundItemCard(index: foundItem).padding(.vertical, 6)
                    }
                    switch store.snoozes(on: .now) {
                    case 0:
                        EmptyView()
                    case 1:
                        Text("Snoozed once. The clock kept counting.")
                            .font(Theme.body).foregroundStyle(Theme.dawnInk.opacity(0.6))
                            .multilineTextAlignment(.center)
                    default:
                        Text("Snoozed twice. The clock kept counting.")
                            .font(Theme.body).foregroundStyle(Theme.dawnInk.opacity(0.6))
                            .multilineTextAlignment(.center)
                    }
                    if alarm.wakeCheck && store.wakeCheck != nil {
                        Text("Wake check in 5 minutes. Stay on your feet.")
                            .font(Theme.body).foregroundStyle(Theme.dawnInk.opacity(0.6))
                            .multilineTextAlignment(.center)
                    }
                    if store.routineOn {
                        RoutineList(
                            ink: Theme.dawnInk,
                            dim: Theme.dawnInk.opacity(0.6),
                            surface: Color.white.opacity(0.6),
                            line: Theme.dawnInk.opacity(0.12)
                        )
                        .padding(.top, 20)
                    }
                }
                .padding(.top, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            if let today, let shareImage {
                ShareLink(
                    item: shareImage,
                    preview: SharePreview(String(localized: "Feet on the floor in \(FloorTimes.clock(today.seconds))"), image: shareImage)
                ) {
                    Label("Share this morning", systemImage: "square.and.arrow.up")
                        .font(Theme.label).foregroundStyle(Theme.dawnInk)
                        .frame(minHeight: 44)
                }
            }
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
        .task(id: today?.seconds) {
            guard let today else { return }
            shareImage = ShareCard.render(seconds: today.seconds, day: store.streak, target: store.profile.targetSeconds)
        }
    }

    private func complete() {
        guard !done else { return }
        done = true
        // The signature moment: the screen turns to dawn, a step lands and a chord settles.
        MorningSound.playResolve()
        MorningHaptics.footfall()
        store.settleMission()
        store.recordFloorTime(firedAt: start, seconds: FloorTimes.seconds(from: start, to: .now))
        let winsBefore = store.wins
        store.recordSuccess()
        foundItem = LostAndFound.newlyFound(winsBefore: winsBefore, winsAfter: store.wins)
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

/// The running clock above a mission. It counts from when the alarm was due.
struct FloorClockHeader: View {
    let start: Date
    var label = String(localized: "SINCE THE ALARM")
    /// "ROUND 8 · ESCAPE WALK". Shown instead of the label when set; the label is still read aloud.
    var round: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = FloorTimes.seconds(from: start, to: context.date)
            VStack(spacing: 2) {
                Text(round ?? label).font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(FloorTimes.clock(seconds)).font(Theme.numeral(34)).foregroundStyle(Theme.sun)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .padding(.bottom, 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(FloorTimes.spoken(seconds)) \(label.lowercased())")
        }
    }
}

/// How long until the next backup rings. Shown above the mission so the silence is not mistaken for the end.
struct NextRingLine: View {
    let at: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(Int(at.timeIntervalSince(context.date).rounded(.up)), 0)
            Text(left > 0 ? String(localized: "Next alarm in \(FloorTimes.clock(left)) unless you finish") : String(localized: "Next alarm is ringing"))
                .font(Theme.label).foregroundStyle(Theme.inkDim)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
                .accessibilityLabel(left > 0 ? String(localized: "Next alarm in \(FloorTimes.spoken(left)) unless you finish") : String(localized: "Next alarm is ringing"))
        }
    }
}

/// The proof a mission or a wake check asks for.
/// A mission whose sensor, camera or saved setup cannot be used becomes sums, so nobody is trapped.
/// Giving up on a mission that could have been done costs more sums than picking math would have.
struct MissionProof: View {
    private enum Fallback { case unavailable, gaveUp }

    @Environment(AppStore.self) private var store
    let mission: MissionKind
    var sums: Int
    var fallbackSums: Int
    var steps: Int
    let onDone: () -> Void
    @State private var fallback: Fallback?
    @State private var spot: Data?

    init(
        mission: MissionKind,
        alarmID: UUID?,
        sums: Int = 3,
        fallbackSums: Int = 6,
        steps: Int = StepMission.morningTarget,
        onDone: @escaping () -> Void
    ) {
        self.mission = mission
        self.sums = sums
        self.fallbackSums = fallbackSums
        self.steps = steps
        self.onDone = onDone
        _spot = State(initialValue: mission == .photo ? SpotStore.load(alarmID) : nil)
    }

    var body: some View {
        proof
            // A locked screen suspends the app and stops the sensors mid-walk.
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    @ViewBuilder
    private var proof: some View {
        if let fallback {
            MathMissionView(needed: fallback == .gaveUp ? fallbackSums : sums, onSolved: onDone)
        } else {
            switch mission {
            case .anchor:
                if let code = store.anchorCode, AnchorCode.isTag(code) {
                    if TagReader.usable {
                        TagAnchorView(expected: code, onMatch: onDone, onFallback: { fallback = .gaveUp })
                    } else {
                        MathMissionView(needed: sums, onSolved: onDone)
                    }
                } else if let code = store.anchorCode, AnchorScanView.scannerUsable {
                    AnchorScanView(
                        mode: .verify(expected: code),
                        onMatch: { _ in onDone() },
                        onFallback: { fallback = .gaveUp }
                    )
                } else {
                    MathMissionView(needed: sums, onSolved: onDone)
                }
            case .steps:
                StepMissionView(
                    target: steps,
                    onDone: onDone,
                    onUnavailable: { fallback = .unavailable },
                    onGiveUp: { fallback = .gaveUp }
                )
            case .photo:
                if let spot {
                    PhotoMissionView(
                        reference: spot,
                        onDone: onDone,
                        onUnavailable: { fallback = .unavailable },
                        onGiveUp: { fallback = .gaveUp }
                    )
                } else {
                    MathMissionView(needed: sums, onSolved: onDone)
                }
            case .light:
                LightMissionView(
                    onDone: onDone,
                    onUnavailable: { fallback = .unavailable },
                    onGiveUp: { fallback = .gaveUp }
                )
            case .math:
                MathMissionView(needed: sums, onSolved: onDone)
            }
        }
    }
}

struct MathMissionView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var needed = 3
    let onSolved: () -> Void
    @State private var a = Int.random(in: 12...49)
    @State private var b = Int.random(in: 12...49)
    @State private var answer = ""
    @State private var solved = 0
    @State private var wrong = false
    /// Counts wrong answers, so each one shakes the field and buzzes once.
    @State private var misses = 0

    var body: some View {
        VStack(spacing: 18) {
            HStack(alignment: .bottom, spacing: 6) {
                Yorgan(mood: .sulk, width: 100)
                SpeechBubble(text: YorganLine.sums.text(store.attitude), maxWidth: 190)
                Spacer(minLength: 0)
            }
            Text("\(solved) / \(needed)").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                .accessibilityLabel("\(solved) of \(needed) solved")
            Text("\(a) + \(b)").font(Theme.numeral(72)).foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.7).lineLimit(1)
                .accessibilityLabel("\(a) plus \(b)")
            Text(verbatim: answer.isEmpty ? "?" : answer)
                .font(Theme.numeral(48))
                .foregroundStyle(wrong ? Theme.sun : (answer.isEmpty ? Theme.inkDim : Theme.ink))
                .frame(maxWidth: .infinity)
                .frame(height: 78)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(wrong ? Theme.sun : Theme.line, lineWidth: wrong ? 1.5 : 1))
                .modifier(Shake(animatableData: CGFloat(misses)))
                .animation(reduceMotion ? nil : .linear(duration: 0.35), value: misses)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(answer.isEmpty ? Text("Answer") : Text(verbatim: answer))
                .accessibilityHint(wrong ? "That answer is wrong." : "Type the sum.")
            Spacer(minLength: 0)
            NumberPad(
                onDigit: { digit in
                    guard answer.count < 3 else { return }
                    wrong = false
                    answer.append(String(digit))
                },
                onDelete: { if !answer.isEmpty { answer.removeLast() } }
            )
        }
        .padding(24)
        .sensoryFeedback(.error, trigger: misses)
        .sensoryFeedback(.success, trigger: solved)
        .onChange(of: answer) { _, value in
            // Checks as soon as the typed answer has as many digits as the right one.
            if value.count >= String(a + b).count { check() }
        }
    }

    private func check() {
        if Int(answer) == a + b {
            solved += 1
            wrong = false
            if solved >= needed { onSolved(); return }
            a = Int.random(in: 12...49)
            b = Int.random(in: 12...49)
        } else {
            wrong = true
            misses += 1
            AccessibilityNotification.Announcement(String(localized: "Wrong answer.")).post()
        }
        answer = ""
    }
}
