import SwiftUI
import UIKit
import UprightCore

struct AlarmEditView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var alarm: AlarmItem
    @State private var time = Date.now
    @State private var showScanner = false
    @State private var chain = false
    @State private var showSpotCamera = false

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
                    MissionPicker(selection: $alarm.mission, difficulty: alarm.difficulty)
                    setup(for: alarm.mission)

                    Card {
                        Toggle("Chain a second mission", isOn: $chain)
                            .foregroundStyle(Theme.ink)
                    }
                    .onChange(of: chain) { _, on in
                        if !on { alarm.chainedMission = nil }
                        else if alarm.chainedMission == nil {
                            alarm.chainedMission = MissionID.allCases.first { $0 != alarm.mission } ?? .math
                        }
                    }
                    if chain, alarm.chainedMission != nil {
                        Text("THEN").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                        MissionPicker(
                            selection: Binding(
                                get: { alarm.chainedMission ?? .math },
                                set: { alarm.chainedMission = $0 == alarm.mission ? nil : $0 }
                            ),
                            excluding: alarm.mission,
                            difficulty: alarm.difficulty
                        )
                        if let second = alarm.chainedMission {
                            setup(for: second)
                        }
                    }

                    Text("DIFFICULTY").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    DifficultyPicker(difficulty: $alarm.difficulty)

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
                        .disabled(alarm.recipe.blocksSave(hasAnchor: store.anchorCode != nil))
                }
            }
            .onAppear {
                time = Calendar.current.date(from: DateComponents(hour: alarm.hour, minute: alarm.minute)) ?? .now
                chain = alarm.chainedMission != nil
            }
            .onChange(of: alarm.mission) { _, mission in
                if alarm.chainedMission == mission { alarm.chainedMission = nil; chain = false }
            }
            .sheet(isPresented: $showScanner) {
                AnchorScanView(mode: .register) { code in
                    store.anchorCode = code
                    showScanner = false
                }
            }
            .sheet(isPresented: $showSpotCamera) {
                CameraShot { image in
                    showSpotCamera = false
                    if let image { alarm.spotPhoto = SpotJPEG.data(from: image) }
                }
            }
        }
    }

    @ViewBuilder
    private func setup(for mission: MissionID) -> some View {
        switch mission {
        case .anchor:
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
        case .photo:
            Button {
                guard UIImagePickerController.isSourceTypeAvailable(.camera) else { return }
                showSpotCamera = true
            } label: {
                Card {
                    HStack {
                        Image(systemName: "camera.viewfinder").foregroundStyle(Theme.sun)
                        Text(alarm.spotPhoto == nil ? "Photograph the spot" : "Spot saved. Retake it.")
                            .foregroundStyle(Theme.ink)
                        Spacer()
                    }
                }
            }
            if alarm.spotPhoto == nil {
                Text("Without a saved spot, this morning uses three sums.")
                    .font(Theme.body).foregroundStyle(Theme.inkDim)
            }
        case .commitment:
            TextField("The sentence you will type", text: $alarm.commitment, axis: .vertical)
                .font(Theme.body)
                .foregroundStyle(Theme.ink)
                .padding()
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            if !CommitmentMatch.isUsable(alarm.commitment) {
                Text("Use at least a short sentence. Otherwise this morning uses three sums.")
                    .font(Theme.body).foregroundStyle(Theme.inkDim)
            }
        default:
            EmptyView()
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
        dismiss()
    }
}
