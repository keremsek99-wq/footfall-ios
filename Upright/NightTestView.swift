import StoreKit
import UIKit
import SwiftUI
import UprightCore

/// Phase 0 of the spec: seven nights on a physical iPhone, one condition each, zero misses.
/// The app fills in the times it can see. The tester answers what only a person can:
/// did it ring, on time, with the right sound. Shown in TestFlight and Debug builds only.
struct NightTestView: View {
    @Environment(AppStore.self) private var store
    @State private var rang: RingAnswer?
    @State private var soundRight = true
    @State private var backups = 0
    @State private var note = ""
    @State private var saved = false

    /// True in TestFlight, Xcode and Debug builds.
    static func isTestBuild() async -> Bool {
        #if DEBUG
        // Store screenshots show the app as customers get it.
        return !ScreenshotMode.active
        #else
        guard let result = try? await AppTransaction.shared, case .verified(let transaction) = result else { return false }
        return transaction.environment != .production
        #endif
    }

    var body: some View {
        let status = NightTest.status(store.nightRecords)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("GATE G0").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                        Text(status.text).font(Theme.body).foregroundStyle(Theme.ink)
                        Text("Seven nights, one condition each, on two iPhones. A late or missing alarm is a miss.")
                            .font(.footnote).foregroundStyle(Theme.inkDim)
                    }
                }
                if let morning = thisMorning {
                    morningCard(morning)
                }
                tonightCard
                if !store.nightRecords.isEmpty {
                    Text("NIGHTS").font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim)
                    ForEach(store.nightRecords.reversed(), id: \.dayKey) { record in
                        Card {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.condition.title).font(.headline).foregroundStyle(Theme.ink)
                                    Text(record.dayKey).font(.footnote).foregroundStyle(Theme.inkDim)
                                }
                                Spacer()
                                Text(record.isMiss ? "Miss" : (record.rang?.title ?? "Open"))
                                    .font(Theme.label)
                                    .foregroundStyle(record.isMiss ? Theme.sun : Theme.inkDim)
                            }
                        }
                    }
                }
                ShareLink(item: report) {
                    Label("Export report", systemImage: "square.and.arrow.up")
                        .font(Theme.label).foregroundStyle(Theme.sun).frame(minHeight: 44)
                }
            }
            .padding(20)
        }
        .nightScreen()
        .navigationTitle("Night test")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadAnswers)
    }

    // MARK: Tonight

    private var tonightCard: some View {
        let condition = NightTest.nextCondition(store.nightRecords)
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("TONIGHT").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                Text(condition.title).font(.headline).foregroundStyle(Theme.ink)
                Text(condition.instructions).font(Theme.body).foregroundStyle(Theme.inkDim)
                if let next = store.nextAlarm {
                    Text("Next alarm: \(next.date.formatted(.dateTime.weekday(.wide).hour().minute()))")
                        .font(.footnote).foregroundStyle(Theme.inkDim)
                } else {
                    Text("No alarm is set. Add one for tomorrow morning first.")
                        .font(.footnote).foregroundStyle(Theme.sun)
                }
            }
        }
    }

    // MARK: This morning

    /// Today's alarm time, once it has passed, with what the app saw.
    private var thisMorning: NightRecord? {
        let calendar = Calendar.current
        let now = Date.now
        let fires = store.alarms.filter(\.enabled).compactMap {
            MorningDebt.lastFire(hour: $0.hour, minute: $0.minute, weekdays: $0.weekdays, now: now, calendar: calendar)
        }
        guard let scheduled = fires.filter({ calendar.isDate($0, inSameDayAs: now) }).min() else { return nil }
        let dayKey = DayKey.make(now, calendar: calendar)
        let existing = store.nightRecords.first { $0.dayKey == dayKey }
        var record = existing ?? NightRecord(dayKey: dayKey, condition: NightTest.nextCondition(store.nightRecords))
        record.scheduled = scheduled
        record.opened = store.missionOpenings.first { $0 >= scheduled && $0.timeIntervalSince(scheduled) < 3 * 3600 }
        if let today = FloorTimes.today(store.floorTimes, now: now, calendar: calendar) {
            record.finished = today.firedAt.addingTimeInterval(TimeInterval(today.seconds))
        }
        return record
    }

    private func morningCard(_ morning: NightRecord) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("THIS MORNING · \(morning.condition.title.uppercased())")
                    .font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                row("Scheduled", morning.scheduled)
                row("Alarm opened the mission", morning.opened)
                row("Mission done", morning.finished)
                if let seconds = NightTest.response(morning) {
                    Text("Opened \(FloorTimes.spoken(seconds)) after the scheduled time.")
                        .font(.footnote).foregroundStyle(Theme.inkDim)
                }
                Text("Did it ring?").font(.headline).foregroundStyle(Theme.ink)
                Picker("Did it ring?", selection: $rang) {
                    ForEach(RingAnswer.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $soundRight) {
                    Text("It was the sound I picked").font(Theme.body).foregroundStyle(Theme.ink)
                }
                .tint(Theme.sun)
                if morning.condition == .ignoreMission {
                    Stepper(value: $backups, in: 0...10) {
                        Text("Backups heard: \(backups)").font(Theme.body).foregroundStyle(Theme.ink)
                    }
                }
                TextField("Notes, e.g. banner swiped away, no lock screen alert", text: $note, axis: .vertical)
                    .font(Theme.body).foregroundStyle(Theme.ink)
                PrimaryButton(title: saved ? "Saved" : "Save this night", enabled: rang != nil) {
                    var record = morning
                    record.rang = rang
                    record.soundRight = soundRight
                    record.backupsRang = morning.condition == .ignoreMission ? backups : nil
                    record.note = note
                    store.nightRecords = NightTest.upsert(record, into: store.nightRecords)
                    saved = true
                }
            }
        }
    }

    private func row(_ label: String, _ date: Date?) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(Theme.inkDim)
            Spacer()
            Text(date.map { $0.formatted(.dateTime.hour().minute().second()) } ?? "not seen")
                .font(.subheadline.monospacedDigit()).foregroundStyle(Theme.ink)
        }
    }

    private func loadAnswers() {
        guard let today = store.nightRecords.first(where: { $0.dayKey == DayKey.make(.now, calendar: .current) }) else { return }
        rang = today.rang
        soundRight = today.soundRight ?? true
        backups = today.backupsRang ?? 0
        note = today.note
    }

    // MARK: Report

    private var report: String {
        var info = utsname()
        uname(&info)
        let machine = withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return NightTest.report(
            store.nightRecords,
            device: machine,
            system: UIDevice.current.systemVersion,
            build: "\(short) (\(build))"
        )
    }
}

/// A short reminder on Home while the gate is open, in test builds only.
struct NightTestBanner: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let status = NightTest.status(store.nightRecords)
        if !status.passed {
            Card {
                VStack(alignment: .leading, spacing: 6) {
                    Text("NIGHT TEST").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                    Text("Tonight: \(NightTest.nextCondition(store.nightRecords).title)")
                        .font(.headline).foregroundStyle(Theme.ink)
                    Text(status.text).font(.footnote).foregroundStyle(Theme.inkDim)
                }
            }
        }
    }
}
