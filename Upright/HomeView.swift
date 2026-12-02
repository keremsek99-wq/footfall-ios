import SwiftUI
import UprightCore

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: AlarmItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if let check = store.wakeCheck, check.fireDate > .now {
                    WakeCheckCard(check: check)
                }
                ForEach(store.alarms) { alarm in
                    Button { editing = alarm } label: { AlarmRow(alarm: alarm) }
                }
                Button {
                    editing = AlarmItem()
                } label: {
                    Label("Add alarm", systemImage: "plus")
                        .font(Theme.label).foregroundStyle(Theme.sun)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Theme.sun.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5])))
                }
            }
            .padding(20)
        }
        .nightScreen()
        .sheet(item: $editing) { alarm in
            AlarmEditView(alarm: alarm)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Wordmark()
                Spacer()
                Label("\(store.streak)", systemImage: "flame.fill")
                    .font(Theme.label).foregroundStyle(Theme.sun)
                    .accessibilityLabel("\(store.streak) day streak")
            }
            if let notice = store.scheduleNotice.text {
                Text(notice).font(Theme.body).foregroundStyle(Theme.sun)
            }
            if let next = store.nextAlarm {
                Text(next.item.timeText).font(Theme.numeral(84)).foregroundStyle(Theme.ink)
                    .accessibilityLabel("Next alarm \(next.item.timeText)")
                Text("Next alarm \(next.date.formatted(.relative(presentation: .named)))")
                    .font(Theme.body).foregroundStyle(Theme.inkDim)
                if store.scheduleNotice == .none,
                   !BackupCoverage.coversNextMorning(backupUntil: next.item.backupUntil, nextFire: next.date) {
                    Text(backupGap).font(Theme.body).foregroundStyle(Theme.inkDim)
                }
            } else {
                Text("--:--").font(Theme.numeral(84)).foregroundStyle(Theme.inkDim)
                Text("No alarm set").font(Theme.body).foregroundStyle(Theme.inkDim)
            }
            floorLines
        }
    }

    @ViewBuilder
    private var floorLines: some View {
        let calendar = Calendar.current
        if let today = FloorClock.today(store.floorMarks, now: .now, calendar: calendar) {
            let parts = calendar.dateComponents([.hour, .minute], from: today)
            Text("Your feet hit the floor at \(ClockText.spoken(hour: parts.hour ?? 0, minute: parts.minute ?? 0)).")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
        }
        if let usual = FloorClock.usualMinutes(from: store.floorMarks, calendar: calendar) {
            Text("Your usual time is \(ClockText.spoken(hour: usual / 60, minute: usual % 60)).")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
        }
    }

    private var backupGap: String { "Your backups are not covering the next morning." }
}

private struct AlarmRow: View {
    let alarm: AlarmItem
    private let letters = ["S", "M", "T", "W", "T", "F", "S"]
    private static func dayName(_ day: Int) -> String {
        ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][day - 1]
    }

    var body: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    Text(alarm.timeText).font(Theme.numeral(36))
                        .foregroundStyle(alarm.enabled ? Theme.ink : Theme.inkDim)
                    HStack(spacing: 6) {
                        ForEach(1...7, id: \.self) { day in
                            Text(letters[day - 1]).font(Theme.label)
                                .foregroundStyle(alarm.weekdays.contains(day) ? Theme.sun : Theme.inkDim.opacity(0.5))
                                .accessibilityLabel(Self.dayName(day))
                                .accessibilityAddTraits(alarm.weekdays.contains(day) ? .isSelected : [])
                        }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Image(systemName: alarm.mission.symbol).foregroundStyle(Theme.sun)
                    if alarm.wakeCheck {
                        Text("WAKE CHECK").font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.inkDim)
                    }
                }
            }
        }
    }
}

/// After the mission the user has to confirm once more, shortly before the wake-check alarm.
/// Confirming too early is not allowed, otherwise people confirm and go back to bed.
private struct WakeCheckCard: View {
    @Environment(AppStore.self) private var store
    let check: PendingWakeCheck
    @State private var proving = false

    /// The check follows the alarm's own mission. An older record has no parent and asks for a sum.
    private var mission: MissionKind {
        store.alarms.first { $0.id == check.parentID }?.mission ?? .math
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, check.fireDate.timeIntervalSince(context.date))
            let open = context.date >= check.fireDate.addingTimeInterval(-WakeCheck.confirmationLead)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("WAKE CHECK").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                    Text(timeString(remaining)).font(Theme.numeral(44)).foregroundStyle(Theme.ink)
                        .accessibilityLabel(remainingLabel(remaining))
                    Text(open ? "Prove it now or the alarm rings again."
                              : "Come back in the last 2 minutes to prove you're still up.")
                        .font(Theme.body).foregroundStyle(Theme.inkDim)
                    PrimaryButton(title: "I'm still up", enabled: open) {
                        guard context.date >= check.fireDate.addingTimeInterval(-WakeCheck.confirmationLead) else { return }
                        proving = true
                    }
                    .accessibilityHint(open ? "Opens a short proof that you are still up." : "Unavailable until the last two minutes.")
                }
            }
        }
        // A tap alone could be done from bed. The check asks for the alarm's own mission again, in a shorter form.
        .fullScreenCover(isPresented: $proving) {
            ZStack(alignment: .topLeading) {
                Theme.night.ignoresSafeArea()
                MissionProof(mission: mission, alarmID: check.parentID, sums: 1, fallbackSums: 3, steps: StepMission.wakeCheckTarget) {
                    AlarmScheduler.cancel(id: check.alarmID)
                    store.wakeCheck = nil
                    proving = false
                }
                Button { proving = false } label: {
                    Image(systemName: "xmark").foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Back")
                .padding(.leading, 12)
            }
            .preferredColorScheme(.dark)
        }
    }

    private func timeString(_ t: TimeInterval) -> String {
        String(format: "%d:%02d", Int(t) / 60, Int(t) % 60)
    }

    private func remainingLabel(_ t: TimeInterval) -> String {
        let total = Int(t)
        return "\(total / 60) minutes \(total % 60) seconds remaining"
    }
}
