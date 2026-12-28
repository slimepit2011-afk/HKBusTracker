import Foundation
#if os(iOS) && canImport(ActivityKit)
import ActivityKit
#endif

/// Snapshot of the bus/train currently pinned to the macOS Menu Bar or iOS Lock Screen Live Activity.
public struct TrackedBusInfo: Equatable, Sendable {
    public let etaId: String
    public let busOperator: BusOperator
    public let route: String
    public let stopName: String
    public let destination: String
    public let etaDate: Date
    public let remarks: String
}

/// Manages the live-tracked departure across macOS (`MenuBarExtra`) and iOS (`ActivityKit` Lock Screen / Dynamic Island).
@MainActor
public final class LiveActivityManager: ObservableObject {
    public static let shared = LiveActivityManager()

    @Published public private(set) var trackedBus: TrackedBusInfo?
    @Published public private(set) var menuBarTitle: String = "HKBus"

    #if os(iOS) && canImport(ActivityKit)
    private var currentActivity: Activity<BusLiveActivityAttributes>?
    #endif
    private var countdownTask: Task<Void, Never>?

    public init() {}

    public func isTracking(_ eta: BusETA) -> Bool {
        trackedBus?.etaId == eta.id
    }

    /// Starts (or updates) live countdown tracking for a specific departure.
    public func startTracking(eta: BusETA, stop: BusStop) {
        guard let etaDate = eta.etaDate else { return }
        let info = TrackedBusInfo(
            etaId: eta.id,
            busOperator: eta.busOperator,
            route: eta.route,
            stopName: stop.localizedName,
            destination: eta.localizedDestination,
            etaDate: etaDate,
            remarks: eta.localizedRemarks
        )
        trackedBus = info
        startMenuBarTicker()

        #if os(iOS) && canImport(ActivityKit)
        Task {
            await endAllActivities()
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            let attributes = BusLiveActivityAttributes(
                route: info.route,
                operatorName: info.busOperator.displayName,
                stopName: info.stopName,
                destination: info.destination
            )
            let state = BusLiveActivityAttributes.ContentState(
                etaDate: info.etaDate,
                remarks: info.remarks
            )
            let content = ActivityContent(state: state, staleDate: info.etaDate.addingTimeInterval(60))
            currentActivity = try? Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        }
        #endif
    }

    public func stopTracking() {
        countdownTask?.cancel()
        countdownTask = nil
        trackedBus = nil
        menuBarTitle = "HKBus"
        #if os(iOS) && canImport(ActivityKit)
        Task {
            await endAllActivities()
        }
        #endif
    }

    private func startMenuBarTicker() {
        countdownTask?.cancel()
        updateMenuBarTitle()
        countdownTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled else { break }
                self?.updateMenuBarTitle()
            }
        }
    }

    private func updateMenuBarTitle() {
        guard let tracked = trackedBus else {
            menuBarTitle = "HKBus"
            return
        }
        let mins = max(0, Int(floor(tracked.etaDate.timeIntervalSinceNow / 60.0)))
        menuBarTitle = mins == 0 ? "\(tracked.route) • Now" : "\(tracked.route) • \(mins)m"
    }

    #if os(iOS) && canImport(ActivityKit)
    private func endAllActivities() async {
        for activity in Activity<BusLiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        currentActivity = nil
    }
    #endif
}
