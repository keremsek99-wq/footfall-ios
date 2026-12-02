import BackgroundTasks
import Foundation

/// Best-effort top-up for the backup horizon.
/// `earliestBeginDate` is a lower bound, not a fire time. iOS may delay this
/// for hours or skip it, and an app update throws the request away until
/// Upright opens again. The alarms that actually ring are the ones already
/// registered with AlarmKit.
private final class Completion: @unchecked Sendable {
    private var finished = false
    func once(_ body: () -> Void) {
        if finished { return }
        finished = true
        body()
    }
}

enum BackupHorizonTask {
    static let identifier = "com.keremsekerci.footfall.backup-horizon"
    static var onRefresh: (@Sendable () async -> Void)?

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let finish = Completion()
            let work = Task {
                await onRefresh?()
                finish.once { refresh.setTaskCompleted(success: !Task.isCancelled) }
            }
            refresh.expirationHandler = {
                work.cancel()
                finish.once { refresh.setTaskCompleted(success: false) }
            }
        }
    }

    static func scheduleIfNeeded() {
        Task {
            let pending = await BGTaskScheduler.shared.pendingTaskRequests()
            guard pending.contains(where: { $0.identifier == identifier }) == false else { return }
            let request = BGAppRefreshTaskRequest(identifier: identifier)
            request.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 60 * 60)
            do {
                try BGTaskScheduler.shared.submit(request)
            } catch {
                // A refused refresh request does not disarm alarms already registered.
            }
        }
    }
}
