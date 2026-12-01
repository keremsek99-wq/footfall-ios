import SwiftUI

struct AlarmEditView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var alarm: AlarmItem
    @State private var time = Date.now
    @State private var showScanner = false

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
                        ForEach(MissionKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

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
                        .disabled(alarm.mission == .anchor && store.anchorCode == nil)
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
        }
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        alarm.hour = c.hour ?? alarm.hour
        alarm.minute = c.minute ?? alarm.minute
        Task {
            // Cancel what AlarmKit holds for the stored version before re-syncing.
            if let old = store.alarms.first(where: { $0.id == alarm.id }) {
                AlarmScheduler.cancelAll(for: old)
            }
            let synced = await AlarmScheduler.sync(alarm)
            if let i = store.alarms.firstIndex(where: { $0.id == synced.id }) {
                store.alarms[i] = synced
            } else {
                store.alarms.append(synced)
            }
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
