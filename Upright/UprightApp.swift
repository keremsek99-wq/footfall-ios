import StoreKit
import SwiftUI
import UprightCore

@main
struct UprightApp: App {
    @State private var store = AppStore.shared

    init() {
        #if DEBUG
        if ScreenshotMode.active {
            ScreenshotMode.seed(AppStore.shared)
            return
        }
        #endif
        BackupHorizonTask.register()
        BackupHorizonTask.onRefresh = {
            await AlarmScheduler.rearmExpired(in: AppStore.shared)
            BackupHorizonTask.scheduleIfNeeded()
        }
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let scene = ScreenshotMode.scene {
                ScreenshotRoot(scene: scene)
                    .environment(store)
                    .tint(Theme.sun)
            } else {
                RootView()
                    .environment(store)
                    .tint(Theme.sun)
            }
            #else
            RootView()
                .environment(store)
                .tint(Theme.sun)
            #endif
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if !store.onboarded {
                OnboardingView()
            } else if !store.isPro {
                PaywallView()
            } else {
                HomeView()
            }
        }
        // The mission always wins over whatever screen is showing.
        .fullScreenCover(item: missionBinding) { alarm in
            MissionView(alarm: alarm)
        }
        // initial: true because onChange does not run for the phase the app
        // launches with. A cold start is the usual way the app is opened.
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            Task { await maintainWhileActive() }
        }
        .task {
            AlarmScheduler.noteAuthorization(in: store)
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await EntitlementRefresh.apply(to: store)
            }
        }
        // Hard paywall: nothing is scheduled with AlarmKit until the user is subscribed.
        // Losing the plan while the app is already open has to drop the alarms then.
        .onChange(of: store.isPro) { _, isPro in
            Task {
                if ProAlarmGate.shouldDisarm(onboarded: store.onboarded, isPro: isPro) {
                    disarmRegisteredAlarms()
                    return
                }
                guard isPro else { return }
                var synced: [AlarmItem] = []
                var notice: ScheduleNotice = .none
                for alarm in store.alarms {
                    let result = await AlarmScheduler.sync(alarm)
                    if result.persist {
                        synced.append(result.item)
                    } else {
                        synced.append(alarm)
                        if notice == .none { notice = result.notice }
                    }
                }
                store.alarms = synced
                store.scheduleNotice = notice
                store.wakeCheck = await AlarmScheduler.restoreHeldWakeCheck(
                    store.wakeCheck,
                    alarmIDs: store.alarms.map(\.id)
                )
            }
        }
    }

    private func maintainWhileActive() async {
        store.releaseStaleMission()
        AlarmScheduler.noteAuthorization(in: store)
        await EntitlementRefresh.apply(to: store)
        guard store.onboarded else { return }
        if ProAlarmGate.shouldDisarm(onboarded: store.onboarded, isPro: store.isPro) {
            disarmRegisteredAlarms()
            return
        }
        store.wakeCheck = await AlarmScheduler.restoreHeldWakeCheck(
            store.wakeCheck,
            alarmIDs: store.alarms.map(\.id)
        )
        // Opening the app by hand while the alarm is owed lands on the mission, not on Home.
        if store.activeMissionAlarmID == nil, let owed = AlarmScheduler.owedMission(in: store) {
            store.activeMissionAlarmID = owed
        }
        if store.scheduleNotice != .permissionOff {
            await AlarmScheduler.rearmExpired(in: store)
        }
        BackupHorizonTask.scheduleIfNeeded()
    }

    private func disarmRegisteredAlarms() {
        for alarm in store.alarms { AlarmScheduler.cancelAll(for: alarm) }
        store.wakeCheck = AlarmScheduler.retainWakeCheck(store.wakeCheck)
    }

    private var missionBinding: Binding<AlarmItem?> {
        Binding(
            get: { store.alarm(for: store.activeMissionAlarmID) },
            set: { if $0 == nil { store.activeMissionAlarmID = nil } }
        )
    }
}
