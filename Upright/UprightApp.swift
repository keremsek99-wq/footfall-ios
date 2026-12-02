import StoreKit
import SwiftUI

@main
struct UprightApp: App {
    @State private var store = AppStore.shared

    init() {
        BackupHorizonTask.register()
        BackupHorizonTask.onRefresh = {
            await AlarmScheduler.rearmExpired(in: AppStore.shared)
            BackupHorizonTask.scheduleIfNeeded()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Theme.sun)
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
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, store.onboarded else { return }
            Task {
                AlarmScheduler.noteAuthorization(in: store)
                await EntitlementRefresh.apply(to: store)
                guard store.isPro else {
                    for alarm in store.alarms { AlarmScheduler.cancelAll(for: alarm) }
                    store.wakeCheck = AlarmScheduler.retainWakeCheck(store.wakeCheck)
                    return
                }
                store.wakeCheck = await AlarmScheduler.restoreHeldWakeCheck(
                    store.wakeCheck,
                    alarmIDs: store.alarms.map(\.id)
                )
                if store.scheduleNotice != .permissionOff {
                    await AlarmScheduler.rearmExpired(in: store)
                }
                BackupHorizonTask.scheduleIfNeeded()
            }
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
        .onChange(of: store.isPro) { _, isPro in
            if !isPro {
                store.wakeCheck = AlarmScheduler.retainWakeCheck(store.wakeCheck)
                return
            }
            Task {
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

    private var missionBinding: Binding<AlarmItem?> {
        Binding(
            get: { store.alarm(for: store.activeMissionAlarmID) },
            set: { if $0 == nil { store.activeMissionAlarmID = nil } }
        )
    }
}
