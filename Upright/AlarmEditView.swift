import SwiftUI
import UIKit
import UprightCore

struct AlarmEditView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var alarm: AlarmItem
    @State private var time = Date.now
    @State private var showScanner = false
    @StateObject private var tagReader = TagReader()
    @State private var tagMessage: String?
    @State private var showSpotCamera = false
    @State private var showPro = false
    /// A spot photographed in this sheet. It is written to disk when the alarm is saved.
    @State private var newSpot: Data?

    private var hasSpot: Bool { newSpot != nil || SpotStore.exists(alarm.id) }
    private var missingSetup: Bool {
        switch alarm.mission {
        case .anchor: return store.anchorCode == nil
        case .photo: return !hasSpot
        case .steps, .light, .math: return false
        }
    }

    /// The phone's own short weekday names ("Mon", "Pzt"), so they follow its language. Index 0 is Sunday.
    private let letters = Calendar.current.shortStandaloneWeekdaySymbols
    /// Calendar weekdays (1 = Sunday) in the order the phone's week starts.
    private let order = (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 }
    private var isNew: Bool { !store.alarms.contains { $0.id == alarm.id } }

    /// Without Pro: Sunrise, the iPhone sound and whatever this alarm already had.
    private var lockedTones: Set<AlarmTone> {
        guard !store.isPro else { return [] }
        var open: Set<AlarmTone> = [.standard, .system]
        if let saved = store.alarms.first(where: { $0.id == alarm.id })?.sound { open.insert(saved) }
        return Set(AlarmTone.allCases).subtracting(open)
    }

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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)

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

                    if let note = weekendNote {
                        Label(note, systemImage: "calendar")
                            .font(.subheadline).foregroundStyle(Theme.inkDim)
                    }

                    Text("MISSION").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    Picker("Mission", selection: $alarm.mission) {
                        ForEach(MissionKind.allCases) { Text($0.short).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: alarm.mission) { _, mission in
                        if mission == .steps { StepSensor.requestAccess() }
                        if mission == .light { LightMeter.requestAccess() }
                    }
                    Text(alarm.mission.detail).font(.footnote).foregroundStyle(Theme.inkDim)

                    if alarm.mission == .photo {
                        Button {
                            guard CameraShot.usable else { return }
                            showSpotCamera = true
                        } label: {
                            Card {
                                HStack {
                                    Image(systemName: "camera.viewfinder").foregroundStyle(Theme.sun)
                                    Text(hasSpot ? "Spot saved. Retake it." : "Photograph the spot")
                                        .foregroundStyle(Theme.ink)
                                    Spacer()
                                }
                            }
                        }
                        if !CameraShot.usable {
                            Text("Camera access is off. Allow it in Settings to save a spot.")
                                .font(.footnote).foregroundStyle(Theme.warning)
                        }
                    }

                    if alarm.mission == .anchor {
                        if let code = store.anchorCode {
                            Text(AnchorCode.isTag(code) ? "Your anchor is an NFC tag." : "Your anchor is a barcode.")
                                .font(.footnote).foregroundStyle(Theme.inkDim)
                        }
                        Button { showScanner = true } label: {
                            Card {
                                HStack {
                                    Image(systemName: "barcode.viewfinder").foregroundStyle(Theme.sun)
                                    Text(store.anchorCode == nil ? "Scan a barcode" : "Use a barcode instead")
                                        .foregroundStyle(Theme.ink)
                                    Spacer()
                                }
                            }
                        }
                        if TagReader.usable {
                            Button(action: registerTag) {
                                Card {
                                    HStack {
                                        Image(systemName: "wave.3.right").foregroundStyle(Theme.sun)
                                        Text(store.anchorCode.map(AnchorCode.isTag) == true ? "Use a different NFC tag" : "Use an NFC tag")
                                            .foregroundStyle(Theme.ink)
                                        Spacer()
                                    }
                                }
                            }
                            .disabled(tagReader.reading)
                        }
                        if let tagMessage {
                            Text(tagMessage).font(.footnote).foregroundStyle(Theme.sun)
                        }
                    }

                    Text("SOUND").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    TonePicker(tone: Binding(get: { alarm.sound }, set: { alarm.tone = $0 }),
                               locked: lockedTones, onLocked: { showPro = true })

                    Text("SNOOZE").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    Picker("Snooze", selection: Binding(get: { alarm.snoozeLimit }, set: { alarm.snoozes = $0 })) {
                        Text("Off").tag(0)
                        Text("Once").tag(1)
                        Text("Twice").tag(2)
                    }
                    .pickerStyle(.segmented)
                    if alarm.snoozeLimit == 0 {
                        Text("Stop opens your mission. There is no snooze.")
                            .font(.footnote).foregroundStyle(Theme.inkDim)
                    } else {
                        Text("Snooze waits for the next ring, about 3 minutes. Your time to floor keeps counting from the first ring.")
                            .font(.footnote).foregroundStyle(Theme.inkDim)
                    }

                    Card {
                        Toggle(isOn: $alarm.wakeCheck) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Wake check").foregroundStyle(Theme.ink)
                                Text("Rings again 5 minutes later unless you confirm you're still up.")
                                    .font(.footnote).foregroundStyle(Theme.inkDim)
                            }
                        }
                    }
                    Card { Toggle("Enabled", isOn: $alarm.enabled).foregroundStyle(Theme.ink) }

                    if let notice = store.scheduleNotice.text {
                        Label(notice, systemImage: "exclamationmark.triangle.fill")
                            .font(Theme.body).foregroundStyle(Theme.warning)
                    }

                    if !isNew {
                        Button("Delete alarm", role: .destructive, action: delete)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(20)
            }
            .nightScreen()
            .navigationTitle(isNew ? "New alarm" : "Edit alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(missingSetup)
                }
            }
            .onAppear {
                time = Calendar.current.date(from: DateComponents(hour: alarm.hour, minute: alarm.minute)) ?? .now
            }
            .sheet(isPresented: $showPro) {
                PaywallView()
            }
            .sheet(isPresented: $showScanner) {
                AnchorScanView(mode: .register) { code in
                    store.anchorCode = code
                    showScanner = false
                }
            }
            .fullScreenCover(isPresented: $showSpotCamera) {
                CameraShot { image in
                    showSpotCamera = false
                    if let image { newSpot = SpotJPEG.data(from: image) }
                }
                .ignoresSafeArea()
            }
        }
    }

    /// Any NFC sticker works: only its identifier is read. Put it where you have to walk to.
    private func registerTag() {
        tagMessage = nil
        tagReader.read(prompt: String(localized: "Hold the top of your iPhone near the tag you want as your anchor.")) { code in
            if let code {
                store.anchorCode = code
                tagMessage = String(localized: "Tag saved. Leave it far from your bed.")
            } else {
                tagMessage = String(localized: "No tag was read. Try again.")
            }
        }
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        alarm.hour = c.hour ?? alarm.hour
        alarm.minute = c.minute ?? alarm.minute
        Task {
            let result = await AlarmScheduler.sync(alarm)
            guard result.persist else {
                store.scheduleNotice = result.notice
                return
            }
            if let newSpot { SpotStore.save(newSpot, for: result.item.id) }
            if let i = store.alarms.firstIndex(where: { $0.id == result.item.id }) {
                store.alarms[i] = result.item
            } else {
                store.alarms.append(result.item)
            }
            store.scheduleNotice = .none
            dismiss()
        }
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
