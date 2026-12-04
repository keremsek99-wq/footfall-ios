import SwiftUI
import UIKit
import UprightCore

struct AlarmEditView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var alarm: AlarmItem
    @State private var time = Date.now
    @State private var showScanner = false
    @State private var showSpotCamera = false
    /// A spot photographed in this sheet. It is written to disk when the alarm is saved.
    @State private var newSpot: Data?

    private var hasSpot: Bool { newSpot != nil || SpotStore.exists(alarm.id) }
    private var missingSetup: Bool {
        switch alarm.mission {
        case .anchor: return store.anchorCode == nil
        case .photo: return !hasSpot
        case .steps, .math: return false
        }
    }

    private let letters = ["S", "M", "T", "W", "T", "F", "S"]
    private var isNew: Bool { !store.alarms.contains { $0.id == alarm.id } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)

                    HStack(spacing: 8) {
                        ForEach(1...7, id: \.self) { day in
                            let on = alarm.weekdays.contains(day)
                            Button {
                                if on { alarm.weekdays.remove(day) } else { alarm.weekdays.insert(day) }
                            } label: {
                                Text(letters[day - 1]).font(Theme.label)
                                    .frame(maxWidth: .infinity).frame(minHeight: 44)
                                    .foregroundStyle(on ? Theme.night : Theme.inkDim)
                                    .background(on ? Theme.sun : Theme.surface)
                                    .clipShape(Circle())
                                    .accessibilityLabel(["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][day - 1])
                                    .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }

                    Text("MISSION").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    Picker("Mission", selection: $alarm.mission) {
                        ForEach(MissionKind.allCases) { Text($0.short).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: alarm.mission) { _, mission in
                        if mission == .steps { StepSensor.requestAccess() }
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
                                .font(.footnote).foregroundStyle(Theme.sun)
                        }
                    }

                    if alarm.mission == .anchor {
                        Button { showScanner = true } label: {
                            Card {
                                HStack {
                                    Image(systemName: "barcode.viewfinder").foregroundStyle(Theme.sun)
                                    Text(store.anchorCode == nil ? "Scan anchor" : "Change anchor")
                                        .foregroundStyle(Theme.ink)
                                    Spacer()
                                }
                            }
                        }
                    }

                    Text("SOUND").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    TonePicker(tone: Binding(get: { alarm.sound }, set: { alarm.tone = $0 }))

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
                        Text(notice).font(Theme.body).foregroundStyle(Theme.sun)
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
