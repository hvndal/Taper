import BackgroundTasks
import Foundation

enum BackgroundRefresh {
    static let identifier = "com.hvndal.prism.refresh"

    /// Call once, before the app finishes launching.
    static func register(model: AppModel) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            schedule()
            // The task must be completed exactly once, and at once when time runs out:
            // the feed requests do not stop just because the waiting task is cancelled.
            let completion = Once()
            let work = Task { @MainActor in
                await model.refresh(force: false)
                await Notifications.check(model: model)
                completion.run { task.setTaskCompleted(success: !Task.isCancelled) }
            }
            task.expirationHandler = {
                work.cancel()
                completion.run { task.setTaskCompleted(success: false) }
            }
        }
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        // Fails in the Simulator and when background refresh is off; there is nothing to do then.
        try? BGTaskScheduler.shared.submit(request)
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false

        func run(_ work: () -> Void) {
            lock.lock()
            let first = !done
            done = true
            lock.unlock()
            if first { work() }
        }
    }
}
