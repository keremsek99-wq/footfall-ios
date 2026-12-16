import SwiftUI
import UIKit
import UprightCore

/// Time and days on top, then one row each for mission, sound, snooze and the wake check.
/// Mission and sound open their own page. Save always answers: it closes the sheet,
/// or it says at the top what is missing or what went wrong.
struct AlarmEditView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var alarm: AlarmItem
    @State private var time = Date.now
    @State private var path: [Page] = []
    @State private var showPro = false
    @State private var saving = false
    @State private var problem: String?
    @State private var confirmDelete = false
    /// A spot photographed on the mission page. It is written to disk when the alarm is saved.
    @State private var newSpot: Data?

    enum Page: Hashable { case mission, sound }

    private var isNew: Bool { !store.alarms.contains { $0.id == alarm.id } }
    private var hasSpot: Bool { newSpot != nil || SpotStore.exists(alarm.id) }

    /// What the chosen mission still needs before it can end an alarm.
    private var setupProblem: String? {
        switch alarm.mission {
        case .anchor where store.anchorCode == nil:
            return String(localized: "Your anchor is not set up yet. Scan a barcode or tap an NFC tag.")
        case .photo where !hasSpot:
            return String(localized: "Photograph your spot first. The alarm ends when you photograph it again.")
        default:
            return nil
        }
    }

    /// Without Pro: Sunrise, the iPhone sound and whatever this alarm already had.
    private var lockedTones: Set<AlarmTone> {
        guard !store.isPro else { return [] }
        var open: Set<AlarmTone> = [.standard, .system]
        if let saved = store.alarms.first(where: { $0.id == alarm.id })?.sound { open.insert(saved) }
        return Set(AlarmTone.allCases).subtracting(open)
    }

    /// Saving turns the alarm on, as in the Clock app, unless the free tier keeps it off.
    private var willRing: Bool { alarm.enabled || store.mayEnable(alarm) }

    /// The phone's own short weekday names ("Mon", "Pzt"), so they follow its language. Index 0 is Sunday.
    private let letters = Calendar.current.shortStandaloneWeekdaySymbols
    /// Calendar weekdays (1 = Sunday) in the order the phone's week starts.
    private let order = (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 }
    private static let weekdays: Set<Int> = [2, 3, 4, 5, 6]
    private static let weekend: Set<Int> = [1, 7]
    private static let everyDay: Set<Int> = [1, 2, 3, 4, 5, 6, 7]

    /// Says so when this alarm and another plan a weekend wake-up an hour or more later.
    private var weekendNote: String? {
        let calendar = Calendar.current
        let c = calendar.dateComponents([.hour, .minute], from: time)
        let editing = WeekendPlan.Alarm(minute: (c.hour ?? 0) * 60 + (c.minute ?? 0), weekdays: alarm.weekdays)
        let others = store.alarms
            .filter { $0.enabled && $0.id != alarm.id }
            .map { WeekendPlan.Alarm(minute: $0.hour * 60 + $0.minute, weekdays: $0.weekdays) }
        switch WeekendPlan.gap(editing: editing, others: others, calendar: calendar) {
        case .thisIsLater(let minutes):
            return String(localized: "This is \(WeekendPlan.durationText(minutes: minutes)) later than your weekday alarm. Under an hour makes Monday easier.")
        case .weekendIsLater(let minutes):
            return String(localized: "Your weekend alarm is \(WeekendPlan.durationText(minutes: minutes)) later than this one. Under an hour makes Monday easier.")
        case nil:
            return nil
        }
    }

    /// "Rings in 8 h 20 min", from the time on the wheel.
    private var ringsIn: String? {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        var draft = alarm
        draft.hour = c.hour ?? alarm.hour
        draft.minute = c.minute ?? alarm.minute
        // Saving a new time or new days drops the skip, so the line does not count on it.
        if let saved = store.alarms.first(where: { $0.id == alarm.id }), !saved.ringsLike(draft) {
            draft.skipDay = nil
        }
        guard let next = draft.nextFire() else { return nil }
        let minutes = Int((next.timeIntervalSinceNow / 60).rounded(.up))
        if minutes < 24 * 60 {
            return String(localized: "Rings in \(WeekendPlan.durationText(minutes: max(minutes, 1)))")
        }
        return String(localized: "Rings \(next.formatted(.relative(presentation: .named)))")
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let problem {
                            Label(problem, systemImage: "exclamationmark.triangle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.warning)
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Theme.warning.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .transition(.opacity)
                        }

                        VStack(spacing: 2) {
                            DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                                .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                            if willRing, let ringsIn {
                                Text(ringsIn).font(.subheadline).foregroundStyle(Theme.inkDim)
                            } else if !willRing {
                                Label("Silent without Pro. Only your first alarm rings.", systemImage: "lock.fill")
                                    .font(.subheadline).foregroundStyle(Theme.inkDim)
                            }
                        }
                        .frame(maxWidth: .infinity)

                        HStack(alignment: .bottom, spacing: 6) {
                            Spacer(minLength: 0)
                            SpeechBubble(text: isNew ? "A new round? Bring it." : "Changing the rules? Cute.",
                                         tail: .trailing, maxWidth: 200)
                            Yorgan(mood: .plotting, width: 72)
                        }

                        days

                        if let note = weekendNote {
                            Label(note, systemImage: "calendar")
                                .font(.footnote).foregroundStyle(Theme.inkDim)
                        }

                        settingsList

                        if alarm.snoozeLimit > 0 {
                            Text("Snooze waits for the next ring, about 3 minutes. Your time to floor keeps counting from the first ring.")
                                .font(.footnote).foregroundStyle(Theme.inkDim)
                        }

                        if !isNew {
                            Button("Delete alarm", role: .destructive) { confirmDelete = true }
                                .frame(maxWidth: .infinity)
                                .padding(.top, 8)
                        }
                    }
                    .padding(20)
                    .id("top")
                }
                .onChange(of: problem) { _, new in
                    guard new != nil else { return }
                    withAnimation { scroller.scrollTo("top", anchor: .top) }
                }
            }
            .nightScreen()
            .navigationTitle(isNew ? "New alarm" : "Edit alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save", action: save)
                    }
                }
            }
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .mission:
                    MissionChoiceView(mission: $alarm.mission, alarmID: alarm.id, newSpot: $newSpot)
                case .sound:
                    SoundChoiceView(tone: Binding(get: { alarm.sound }, set: { alarm.tone = $0 }),
                                    locked: lockedTones, onLocked: { showPro = true })
                }
            }
            .onAppear {
                time = Calendar.current.date(from: DateComponents(hour: alarm.hour, minute: alarm.minute)) ?? .now
            }
            .onChange(of: alarm.mission) { _, _ in
                if setupProblem == nil { problem = nil }
            }
            .onChange(of: store.anchorCode) { _, _ in
                if setupProblem == nil { problem = nil }
            }
            .onChange(of: newSpot) { _, _ in
                if setupProblem == nil { problem = nil }
            }
            .confirmationDialog("Delete this alarm?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete alarm", role: .destructive, action: delete)
            }
            .sheet(isPresented: $showPro) {
                PaywallView()
            }
        }
    }

    // MARK: Days

    private var days: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(order, id: \.self) { day in
                    let on = alarm.weekdays.contains(day)
                    Button {
                        if on { alarm.weekdays.remove(day) } else { alarm.weekdays.insert(day) }
                    } label: {
                        Text(letters[day - 1]).font(Theme.label)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity).frame(minHeight: 44)
                            .foregroundStyle(on ? Theme.night : Theme.inkDim)
                            .background(on ? Theme.sun : Theme.surface)
                            .clipShape(Circle())
                            .accessibilityLabel(Calendar.current.standaloneWeekdaySymbols[day - 1])
                            .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            HStack(spacing: 8) {
                preset("Every day", Self.everyDay)
                preset("Weekdays", Self.weekdays)
                preset("Weekends", Self.weekend)
            }
            if alarm.weekdays.isEmpty {
                Text("No day picked: it rings once.")
                    .font(.footnote).foregroundStyle(Theme.inkDim)
            }
        }
    }

    private func preset(_ title: LocalizedStringKey, _ set: Set<Int>) -> some View {
        let on = alarm.weekdays == set
        return Button { alarm.weekdays = set } label: {
            Text(title).font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity).frame(minHeight: 34)
                .foregroundStyle(on ? Theme.sun : Theme.inkDim)
                .background(on ? Theme.sun.opacity(0.14) : Theme.surface)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(on ? Theme.sun : Theme.line))
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Settings list

    private var settingsList: some View {
        VStack(spacing: 0) {
            row(symbol: "tag", title: "Label") {
                TextField("", text: Binding(get: { alarm.label ?? "" }, set: { alarm.label = String($0.prefix(30)) }),
                          prompt: Text("Alarm").foregroundStyle(Theme.inkDim))
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(Theme.ink)
                    .submitLabel(.done)
            }
            divider
            NavigationLink(value: Page.mission) {
                row(symbol: alarm.mission.symbol, title: "Mission") {
                    if setupProblem != nil {
                        Label("Needs setup", systemImage: "exclamationmark.circle.fill")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.warning)
                    } else {
                        Text(alarm.mission.title).foregroundStyle(Theme.inkDim)
                    }
                    chevron
                }
            }
            .buttonStyle(.plain)
            divider
            NavigationLink(value: Page.sound) {
                row(symbol: "speaker.wave.2", title: "Sound") {
                    Text(alarm.sound.title).foregroundStyle(Theme.inkDim)
                    chevron
                }
            }
            .buttonStyle(.plain)
            divider
            row(symbol: "zzz", title: "Snooze limit") {
                Picker("Snooze", selection: Binding(get: { alarm.snoozeLimit }, set: { alarm.snoozes = $0 })) {
                    Text("Off").tag(0)
                    Text("Once").tag(1)
                    Text("Twice").tag(2)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(Theme.inkDim)
            }
            divider
            HStack(spacing: 14) {
                Image(systemName: "checkmark.shield").foregroundStyle(Theme.sun).frame(width: 24)
                    .accessibilityHidden(true)
                Toggle(isOn: $alarm.wakeCheck) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Wake check").foregroundStyle(Theme.ink)
                        Text("Rings again 5 minutes later unless you confirm you're still up.")
                            .font(.footnote).foregroundStyle(Theme.inkDim)
                    }
                }
                .tint(Theme.sun)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line))
    }

    private func row<Trailing: View>(symbol: String, title: LocalizedStringKey,
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).foregroundStyle(Theme.sun).frame(width: 24)
                .accessibilityHidden(true)
            Text(title).foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            trailing()
        }
        .lineLimit(1)
        .padding(.horizontal, 16)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.inkDim)
            .accessibilityHidden(true)
    }

    private var divider: some View {
        Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 54)
    }

    // MARK: Save and delete

    private func save() {
        if let setupProblem {
            fail(setupProblem)
            path = [.mission]
            return
        }
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        alarm.hour = c.hour ?? alarm.hour
        alarm.minute = c.minute ?? alarm.minute
        let label = alarm.label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        alarm.label = label.isEmpty ? nil : label
        if !alarm.enabled && store.mayEnable(alarm) { alarm.enabled = true }
        // A skip belongs to the time and days it was made for. A new time or new days ring as set.
        // A stale key is dropped too, or a later time on that day would bring it back.
        var droppedSkip: String?
        if let saved = store.alarms.first(where: { $0.id == alarm.id }), !saved.ringsLike(alarm) {
            droppedSkip = saved.skipped()?.dayKey
            alarm.skipDay = nil
        }
        saving = true
        Task {
            let result = await AlarmScheduler.sync(alarm)
            saving = false
            guard result.persist else {
                store.scheduleNotice = result.notice
                fail(result.notice.text ?? String(localized: "That did not schedule."))
                return
            }
            if let newSpot { SpotStore.save(newSpot, for: result.item.id) }
            if let i = store.alarms.firstIndex(where: { $0.id == result.item.id }) {
                store.alarms[i] = result.item
            } else {
                store.alarms.append(result.item)
            }
            if let droppedSkip { store.noteSkip(droppedSkip, on: false) }
            store.scheduleNotice = .none
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }

    private func fail(_ message: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        withAnimation { problem = message }
    }

    private func delete() {
        if let old = store.alarms.first(where: { $0.id == alarm.id }) {
            AlarmScheduler.cancelAll(for: old)
        }
        store.alarms.removeAll { $0.id == alarm.id }
        SpotStore.delete(alarm.id)
        dismiss()
    }
}
