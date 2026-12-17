import AppIntents
import UprightCore

/// "Is Yorgan ready?": answers the question the Home screen answers, without opening the app.
struct AlarmReadyIntent: AppIntent {
    static let title: LocalizedStringResource = "Is my alarm ready?"
    static let description = IntentDescription("Says when Yorgan rings next and whether its backups are armed.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.shared
        guard let next = store.nextAlarm else {
            return .result(dialog: "No alarm is set in Yorgan.")
        }
        let when = next.date.formatted(.dateTime.weekday(.wide).hour().minute())
        if let notice = store.scheduleNotice.text {
            return .result(dialog: "Not ready: \(notice)")
        }
        if BackupCoverage.coversNextMorning(backupUntil: next.item.backupUntil, nextFire: next.date) {
            return .result(dialog: "Ready. Yorgan rings \(when), then every 3 minutes until you are up.")
        }
        return .result(dialog: "Yorgan rings \(when), but the backups are not armed. Open Yorgan to fix it.")
    }
}

struct FootfallShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AlarmReadyIntent(),
            phrases: [
                "Is \(.applicationName) ready",
                "When does \(.applicationName) ring",
                "Check \(.applicationName)"
            ],
            shortTitle: "Is my alarm ready?",
            systemImageName: "alarm"
        )
    }
}
