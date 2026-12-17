import SwiftUI
import UIKit
import UprightCore

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: AlarmItem?
    @State private var showSettings = false
    @State private var showInsights = false
    @State private var showPro = false
    @State private var showLost = false
    @State private var testBuild = false
    /// A skip asked for close to the ring. It is set once the mission is done.
    @State private var skipProof: SkipRequest?

    struct SkipRequest: Identifiable {
        let alarm: AlarmItem
        let slot: FireSlot
        var id: String { alarm.id.uuidString + slot.dayKey }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if testBuild {
                    Button { showSettings = true } label: { NightTestBanner() }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens Settings, where the night test is.")
                }
                if let check = store.wakeCheck, check.fireDate > .now {
                    WakeCheckCard(check: check)
                }
                if !wonToday, let missed = store.missedMorning() {
                    MissedMorningCard(alarm: missed.alarm) { editing = missed.alarm }
                }
                ForEach(store.alarms) { alarm in
                    AlarmRow(
                        alarm: alarm,
                        paused: store.pausedAlarmIDs.contains(alarm.id),
                        onEdit: { editing = alarm },
                        onToggle: { on in
                            // Without Pro one alarm is on at a time.
                            if on && !store.mayEnable(alarm) { showPro = true } else { setEnabled(alarm, on) }
                        },
                        onSkip: { requestSkip(alarm) },
                        onUndoSkip: { setSkip(alarm, nil) }
                    )
                }
                Button {
                    guard store.mayAddAlarm else {
                        showPro = true
                        return
                    }
                    // A new alarm starts with the mission already in use, so it can be saved without setup.
                    var fresh = AlarmItem()
                    fresh.mission = store.alarms.first?.mission ?? .steps
                    fresh.tone = .standard
                    editing = fresh
                } label: {
                    Label(store.mayAddAlarm ? LocalizedStringKey("Add alarm") : LocalizedStringKey("Add alarm · Pro"), systemImage: store.mayAddAlarm ? "plus" : "lock.fill")
                        .font(Theme.label).foregroundStyle(Theme.sun)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Theme.sun.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5])))
                }
                Button { if store.isPro { showInsights = true } else { showPro = true } } label: { FloorTimeCard() }
                    .buttonStyle(.plain)
                    .accessibilityHint(store.isPro ? LocalizedStringKey("Opens insights: 30 days and how steady your wake-up time is.")
                                                   : LocalizedStringKey("Insights come with Yorgan Pro."))
                Button { showLost = true } label: { LostAndFoundRow() }
                    .buttonStyle(.plain)
                if store.routineOn, FloorTimes.today(store.floorTimes, now: .now, calendar: .current) != nil {
                    Card {
                        RoutineList(ink: Theme.ink, dim: Theme.inkDim, surface: Theme.night, line: Theme.line)
                    }
                }
            }
            .padding(20)
        }
        .nightScreen()
        .sheet(item: $editing) { alarm in
            AlarmEditView(alarm: alarm)
        }
        .sheet(isPresented: $showInsights) {
            InsightsView()
        }
        .sheet(isPresented: $showLost) {
            LostAndFoundView()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showPro) {
            PaywallView()
        }
        // Skipping inside the last hours before the ring is earned with the alarm's own mission.
        .fullScreenCover(item: $skipProof) { request in
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Button { skipProof = nil } label: {
                        Image(systemName: "xmark").foregroundStyle(Theme.ink)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    Text("Skipping this close to the alarm takes your mission. It is the same proof as in the morning.")
                        .font(.footnote).foregroundStyle(Theme.inkDim)
                        .padding(.top, 12)
                }
                .padding(.horizontal, 12)
                MissionProof(mission: request.alarm.mission, alarmID: request.alarm.id) {
                    skipProof = nil
                    // The ring may have come while the mission was running. Then there is nothing left to skip.
                    guard request.slot.fireDate > .now else { return }
                    setSkip(request.alarm, request.slot.dayKey)
                }
            }
            .background(Theme.night.ignoresSafeArea())
            .preferredColorScheme(.dark)
        }
        .task { testBuild = await NightTestView.isTestBuild() }
    }

    /// Yorgan's mood up top: sulking after a won morning, gloating after a lost one.
    private var headerMood: Yorgan.Mood {
        if wonToday { return .sulk }
        return store.missedMorning() == nil ? .plotting : .smug
    }

    private var headerLine: LocalizedStringKey {
        if wonToday { return "Yorgan is sulking" }
        return store.missedMorning() == nil ? "Yorgan is plotting" : "Yorgan is gloating"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Wordmark()
                Spacer()
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape").foregroundStyle(Theme.inkDim)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Settings")
            }
            if let notice = store.scheduleNotice.text {
                Label(notice, systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.body).foregroundStyle(Theme.warning)
            }
            if let next = store.nextAlarm {
                Text("NEXT ROUND").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
                HStack(alignment: .bottom, spacing: 8) {
                    Text(next.item.timeText).font(Theme.numeral(84)).foregroundStyle(Theme.ink)
                        .minimumScaleFactor(0.6).lineLimit(1)
                        .accessibilityLabel("Next alarm \(next.item.timeText)")
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(headerLine).font(.caption.weight(.bold)).foregroundStyle(Theme.sun)
                        Yorgan(mood: headerMood, width: 110)
                    }
                }
                Text("Next alarm \(next.date.formatted(.relative(presentation: .named)))")
                    .font(Theme.body).foregroundStyle(Theme.inkDim)
                // Answers "will it ring tomorrow?" in one line: ready, or what is wrong.
                if store.scheduleNotice == .none {
                    if BackupCoverage.coversNextMorning(backupUntil: next.item.backupUntil, nextFire: next.date) {
                        Label {
                            Text("Ready. It rings through Silent and Focus, then every 3 minutes until you are up.")
                                .foregroundStyle(Theme.inkDim)
                        } icon: {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.sun)
                        }
                        .font(Theme.body)
                    } else {
                        Label(backupGap, systemImage: "exclamationmark.triangle.fill")
                            .font(Theme.body).foregroundStyle(Theme.warning)
                    }
                }
            } else {
                HStack(alignment: .bottom) {
                    Text("--:--").font(Theme.numeral(84)).foregroundStyle(Theme.inkDim)
                    Spacer(minLength: 0)
                    Yorgan(mood: .smug, width: 110)
                }
                Text("No alarm set. Yorgan wins by default.").font(Theme.body).foregroundStyle(Theme.inkDim)
            }
        }
    }

    /// This morning's mission is done: Yorgan sulks until the evening.
    private var wonToday: Bool {
        FloorTimes.today(store.floorTimes, now: .now, calendar: .current) != nil
    }

    private var backupGap: String { String(localized: "Your backups are not covering the next morning.") }

    /// Same path as saving from the editor: the system alarms are changed first, the store follows.
    /// Turning an alarm off also drops a skip it had.
    private func setEnabled(_ alarm: AlarmItem, _ on: Bool) {
        var updated = alarm
        updated.enabled = on
        if !on { updated.skipDay = nil }
        Task {
            let result = await AlarmScheduler.sync(updated)
            guard result.persist else {
                store.scheduleNotice = result.notice
                return
            }
            if let i = store.alarms.firstIndex(where: { $0.id == result.item.id }) {
                store.alarms[i] = result.item
            }
            if !on, let previous = alarm.skipped() { store.noteSkip(previous.dayKey, on: false) }
            store.scheduleNotice = .none
        }
    }

    /// "Skip": far from the ring it is one tap; close to it, the mission comes first.
    /// Nothing happens while this alarm's morning is owed.
    private func requestSkip(_ alarm: AlarmItem) {
        guard let slot = alarm.skippable(), AlarmScheduler.owedMission(in: store) != alarm.id else { return }
        if SkipPlan.needsProof(skippedFire: slot.fireDate, now: .now) {
            skipProof = SkipRequest(alarm: alarm, slot: slot)
        } else {
            setSkip(alarm, slot.dayKey)
        }
    }

    /// Sets or clears the skipped morning through the same sync as every other change.
    private func setSkip(_ alarm: AlarmItem, _ dayKey: String?) {
        guard let current = store.alarms.first(where: { $0.id == alarm.id }) else { return }
        var updated = current
        let previous = current.skipped()?.dayKey
        updated.skipDay = dayKey
        Task {
            let result = await AlarmScheduler.sync(updated)
            guard result.persist else {
                store.scheduleNotice = result.notice
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                return
            }
            if let i = store.alarms.firstIndex(where: { $0.id == result.item.id }) {
                store.alarms[i] = result.item
            }
            if let dayKey {
                store.noteSkip(dayKey, on: true)
            } else if let previous {
                store.noteSkip(previous, on: false)
            }
            store.scheduleNotice = .none
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

/// The number the app is about: seconds from the alarm to the finished mission.
/// Today's time, the last seven mornings as bars, and the usual and best times.
private struct FloorTimeCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let calendar = Calendar.current
        let list = store.floorTimes
        let today = FloorTimes.today(list, now: .now, calendar: calendar)
        let usual = FloorTimes.usual(list, now: .now, calendar: calendar)
        let best = FloorTimes.best(list)
        let recent = FloorTimes.recent(list)
        let target = store.profile.targetSeconds
        let tallest = max(recent.map(\.seconds).max() ?? 1, target ?? 0, 1)
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("TIME TO FLOOR").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                    Spacer()
                    if store.streak > 0 {
                        Label("\(store.streak)", systemImage: "flame.fill")
                            .font(Theme.label).foregroundStyle(Theme.sun)
                            .accessibilityLabel(store.streak == 1 ? "1 day streak" : "\(store.streak) day streak")
                    }
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.inkDim)
                        .accessibilityHidden(true)
                }
                if list.isEmpty {
                    Text("--:--").font(Theme.numeral(44)).foregroundStyle(Theme.inkDim)
                        .accessibilityLabel("No time yet")
                    Text(target.map { String(localized: "Your next alarm starts the clock. Your target is \(FloorTimes.clock($0)).") }
                         ?? String(localized: "Your next alarm starts the clock. It stops when your mission is done."))
                        .font(Theme.body).foregroundStyle(Theme.inkDim)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(FloorTimes.clock(today?.seconds ?? usual ?? 0))
                            .font(Theme.numeral(44)).foregroundStyle(Theme.ink)
                            .accessibilityLabel(FloorTimes.spoken(today?.seconds ?? usual ?? 0))
                        Text(today == nil ? "your usual" : "this morning")
                            .font(Theme.body).foregroundStyle(Theme.inkDim)
                    }
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(Array(recent.enumerated()), id: \.offset) { _, entry in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(calendar.isDate(entry.firedAt, inSameDayAs: .now) ? Theme.sun : Theme.sun.opacity(0.35))
                                .frame(height: 8 + 44 * CGFloat(entry.seconds) / CGFloat(tallest))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 52, alignment: .bottom)
                    .overlay(alignment: .bottom) {
                        // The target as a line across the bars.
                        if let target {
                            Rectangle().fill(Theme.ink.opacity(0.45)).frame(height: 1)
                                .offset(y: -(8 + 44 * CGFloat(target) / CGFloat(tallest)))
                        }
                    }
                    .accessibilityHidden(true)
                    HStack(spacing: 0) {
                        stat("Usual", usual.map(FloorTimes.clock) ?? "--:--")
                        stat("Best", best.map(FloorTimes.clock) ?? "--:--")
                        stat("Target", target.map(FloorTimes.clock) ?? "--:--")
                    }
                    if let week = WeekSummary.make(list, target: target, now: .now, calendar: calendar), week.mornings >= 2 {
                        Text(week.text).font(.footnote).foregroundStyle(Theme.inkDim)
                    }
                }
            }
        }
    }

    private func stat(_ label: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.headline, design: .rounded).monospacedDigit()).foregroundStyle(Theme.ink)
            Text(label).font(.footnote).foregroundStyle(Theme.inkDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct AlarmRow: View {
    let alarm: AlarmItem
    /// On, but silent until Pro (a plan ended with several alarms on).
    var paused = false
    let onEdit: () -> Void
    let onToggle: (Bool) -> Void
    var onSkip: () -> Void = {}
    var onUndoSkip: () -> Void = {}
    /// The phone's own short weekday names, so they follow its language. Index 0 is Sunday.
    private let letters = Calendar.current.shortStandaloneWeekdaySymbols
    /// Calendar weekdays (1 = Sunday) in the order the phone's week starts.
    private let order = (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 }
    private static func dayName(_ day: Int) -> String {
        Calendar.current.standaloneWeekdaySymbols[day - 1]
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Button(action: onEdit) {
                        VStack(alignment: .leading, spacing: 8) {
                            if let label = alarm.label {
                                Text(label).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(alarm.enabled && !paused ? Theme.ink : Theme.inkDim)
                                    .lineLimit(1)
                            }
                            Text(alarm.timeText).font(Theme.numeral(36))
                                .foregroundStyle(alarm.enabled && !paused ? Theme.ink : Theme.inkDim)
                            HStack(spacing: 6) {
                                ForEach(order, id: \.self) { day in
                                    Text(letters[day - 1]).font(.caption2.weight(.semibold))
                                        .foregroundStyle(alarm.weekdays.contains(day) ? Theme.sun : Theme.inkDim.opacity(0.5))
                                        .accessibilityLabel(Self.dayName(day))
                                        .accessibilityAddTraits(alarm.weekdays.contains(day) ? .isSelected : [])
                                }
                            }
                            Label(alarm.wakeCheck ? "\(alarm.mission.title) · \(alarm.sound.title) · wake check"
                                                  : "\(alarm.mission.title) · \(alarm.sound.title)",
                                  systemImage: alarm.mission.symbol)
                                .font(.footnote).foregroundStyle(Theme.inkDim)
                            if paused {
                                Label("Silent without Pro. Only your first alarm rings.", systemImage: "lock.fill")
                                    .font(.footnote).foregroundStyle(Theme.warning)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Edits this alarm.")
                    Toggle("Alarm on", isOn: Binding(get: { alarm.enabled }, set: onToggle))
                        .labelsHidden()
                        .tint(Theme.sun)
                }
                if alarm.enabled && !paused {
                    skipLine
                }
            }
        }
    }

    /// "Skip Fri 25 Dec" for a repeating alarm, or the skipped morning with Undo.
    @ViewBuilder
    private var skipLine: some View {
        if let skipped = alarm.skipped() {
            HStack(spacing: 8) {
                Label {
                    Text(skippedText(skipped.fireDate))
                } icon: {
                    Image(systemName: "moon.zzz.fill").foregroundStyle(Theme.sun)
                }
                .font(.footnote).foregroundStyle(Theme.inkDim)
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Undo", action: onUndoSkip)
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.sun)
                    .frame(minHeight: 44)
                    .accessibilityHint("The alarm rings that morning after all.")
            }
            .padding(.top, 4)
        } else if let next = alarm.skippable() {
            Button(action: onSkip) {
                Label(String(localized: "Skip \(Self.dayText(next.fireDate))"), systemImage: "moon.zzz")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.sun)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityHint("That morning stays quiet. The alarm rings as usual after it.")
            .padding(.top, 4)
        }
    }

    private func skippedText(_ fire: Date) -> String {
        guard let back = alarm.nextFire() else {
            return String(localized: "Skipping \(Self.dayText(fire)).")
        }
        return String(localized: "Skipping \(Self.dayText(fire)). Rings again \(Self.dayText(back)).")
    }

    /// "Fri 25 Dec", in the phone's language.
    private static func dayText(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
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
        return String(localized: "\(total / 60) minutes \(total % 60) seconds remaining")
    }
}

/// After a morning Yorgan won: the whole backup chain rang and no mission was finished.
/// No guilt, a rematch, and a way to make tomorrow harder for him.
struct MissedMorningCard: View {
    let alarm: AlarmItem
    let onTougher: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Yorgan(mood: .smug, width: 96)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Yorgan got you today.")
                        .font(.title3.weight(.heavy)).foregroundStyle(Theme.ink)
                    Text("Your \(alarm.timeText) alarm rang through every backup.")
                        .font(.subheadline).foregroundStyle(Theme.inkDim)
                }
            }
            if let next = alarm.nextFire() {
                Text("Rematch: \(next.formatted(.dateTime.weekday(.abbreviated).hour().minute()))")
                    .font(.subheadline.weight(.bold)).foregroundStyle(Theme.sun)
            }
            Button(action: onTougher) {
                Text("Pick a tougher mission")
                    .font(.headline).foregroundStyle(Theme.night)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Theme.sun, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(Color.hex(0x3A1E24), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.hex(0x6B3440), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}
