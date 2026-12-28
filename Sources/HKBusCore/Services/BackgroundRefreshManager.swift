import Foundation
#if os(iOS) && canImport(BackgroundTasks)
import BackgroundTasks
#endif

/// Schedules and executes `BGAppRefreshTask` refreshes so iOS Lock Screen Live Activities
/// and Home Screen widgets stay accurate when a bus gets delayed in traffic.
@MainActor
public final class BackgroundRefreshManager {
    public static let shared = BackgroundRefreshManager()
    public static let taskIdentifier = "com.hkbus.HKBusTracker.etaRefresh"

    private init() {}

    /// Registers the background ETA refresh handler. Call once during app launch (`init()`).
    public func register() {
        #if os(iOS) && canImport(BackgroundTasks)
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                await BackgroundRefreshManager.shared.handleRefreshTask(refreshTask)
            }
        }
        #endif
    }

    /// Schedules the next background ETA refresh (minimum 60 seconds from now; iOS controls exact fire time).
    public func scheduleNextRefresh(afterSeconds seconds: TimeInterval = 60) {
        #if os(iOS) && canImport(BackgroundTasks)
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: max(60, seconds))
        try? BGTaskScheduler.shared.submit(request)
        #endif
    }

    #if os(iOS) && canImport(BackgroundTasks)
    private func handleRefreshTask(_ task: BGAppRefreshTask) async {
        let refreshJob = Task { @MainActor in
            await LiveActivityManager.shared.refreshActiveLiveActivityFromAPI()
            SharedWidgetStore.reloadTimelines()
            return true
        }

        task.expirationHandler = {
            refreshJob.cancel()
        }

        let success = await refreshJob.value
        task.setTaskCompleted(success: success)

        // Reschedule if user is still tracking a Live Activity or navigating
        if SharedWidgetStore.shared.loadTrackedActivityContext() != nil || TripNavigationManager.shared.isNavigating {
            scheduleNextRefresh(afterSeconds: 90)
        }
    }
    #endif
}
