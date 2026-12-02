import SwiftUI
import StoreKit

/// Full-screen, no close button. The only way out is finishing the mission.
/// On success the screen turns from night to dawn: the one light moment in the app.
struct MissionView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let alarm: AlarmItem
    @State private var done = false

    var body: some View {
        ZStack {
            (done ? Theme.dawn : Theme.night).ignoresSafeArea()
            if done {
                success
            } else {
                MissionProof(mission: alarm.mission, onDone: complete)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: done)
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

    private func complete() {
        guard !done else { return }
        done = true
        store.settleMission()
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

/// The proof a mission or a wake check asks for.
/// The anchor scan is used when there is a saved anchor and a camera that works.
/// Otherwise it is sums, so a denied camera or a missing anchor never traps anyone.
/// Giving up on the scan costs more sums than picking math would have.
struct MissionProof: View {
    @Environment(AppStore.self) private var store
    let mission: MissionKind
    var sums = 3
    var fallbackSums = 6
    let onDone: () -> Void
    @State private var gaveUpScan = false

    var body: some View {
        if mission == .anchor, !gaveUpScan, let code = store.anchorCode, AnchorScanView.scannerUsable {
            AnchorScanView(
                mode: .verify(expected: code),
                onMatch: { _ in onDone() },
                onFallback: { gaveUpScan = true }
            )
        } else {
            MathMissionView(needed: gaveUpScan ? fallbackSums : sums, onSolved: onDone)
        }
    }
}

struct MathMissionView: View {
    var needed = 3
    let onSolved: () -> Void
    @State private var a = Int.random(in: 12...49)
    @State private var b = Int.random(in: 12...49)
    @State private var answer = ""
    @State private var solved = 0
    @State private var wrong = false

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
            a = Int.random(in: 12...49)
            b = Int.random(in: 12...49)
        } else {
            wrong = true
            AccessibilityNotification.Announcement("Wrong answer.").post()
        }
        answer = ""
    }
}
