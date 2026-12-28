import Foundation
#if os(iOS) && canImport(ActivityKit)
import ActivityKit
#endif

/// Snapshot of the bus/train currently pinned to the macOS Menu Bar or iOS Lock Screen Live Activity.
public struct TrackedBusInfo: Equatable, Sendable {
    public let etaId: String
    public let busOperator: BusOperator
    public let route: String
    public let stopId: String
    public let direction: String
    public let stopName: String
    public let destination: String
    public let etaDate: Date
    public let secondaryETADates: [Date]
    public let remarks: String
}

/// Manages the live-tracked departure across macOS (`MenuBarExtra`) and iOS (`ActivityKit` Lock Screen / Dynamic Island),
/// including backup ETAs, operator brand styling, active `導航` progress bar, and background API refresh.
@MainActor
public final class LiveActivityManager: ObservableObject {
    public static let shared = LiveActivityManager()

    @Published public private(set) var trackedBus: TrackedBusInfo?
    @Published public private(set) var menuBarTitle: String = "HKBus"

    #if os(iOS) && canImport(ActivityKit)
    private var currentActivity: Activity<BusLiveActivityAttributes>?
    #endif
    private var activityTask: Task<Void, Never>?
    private var activityGeneration: Int = 0
    private var countdownTask: Task<Void, Never>?

    public init() {}

    public func isTracking(_ eta: BusETA) -> Bool {
        trackedBus?.etaId == eta.id
    }

    /// Starts (or updates) live countdown tracking for a specific departure with optional 2nd/3rd backup ETAs.
    public func startTracking(eta: BusETA, stop: BusStop, allGroupETAs: [BusETA] = []) {
        guard let etaDate = eta.etaDate else { return }
        let backupDates = allGroupETAs
            .compactMap(\.etaDate)
            .filter { $0 > etaDate.addingTimeInterval(30) }
            .sorted()
            .prefix(2)
            .map { $0 }

        let info = TrackedBusInfo(
            etaId: eta.id,
            busOperator: eta.busOperator,
            route: eta.route,
            stopId: stop.stopId,
            direction: eta.direction,
            stopName: stop.localizedName,
            destination: eta.localizedDestination,
            etaDate: etaDate,
            secondaryETADates: backupDates,
            remarks: eta.localizedRemarks
        )
        trackedBus = info
        startMenuBarTicker()

        let context = WidgetTrackedActivityContext(
            stopId: stop.stopId,
            operatorRaw: eta.busOperator.rawValue,
            route: eta.route,
            direction: eta.direction,
            stopName: stop.localizedName,
            destination: eta.localizedDestination,
            lineColorHex: eta.busOperator == .mtr ? Self.mtrLineHex(eta.route) : nil
        )
        SharedWidgetStore.shared.saveTrackedActivityContext(context)

        // Also update pinned ETA snapshot for Home Screen & Lock Screen widgets
        let pinned = WidgetPinnedETA(
            id: eta.id,
            busOperator: eta.busOperator,
            route: eta.route,
            destinationEN: eta.destinationEN,
            destinationTC: eta.destinationTC,
            etaDate: etaDate,
            secondaryETADates: backupDates,
            stopId: stop.stopId,
            stopNameEN: stop.nameEN,
            stopNameTC: stop.nameTC,
            remarks: eta.localizedRemarks
        )
        var existing = SharedWidgetStore.shared.loadSnapshot().pinnedETAs.filter {
            !($0.busOperator == pinned.busOperator && $0.route == pinned.route && $0.stopId == pinned.stopId)
        }
        existing.insert(pinned, at: 0)
        SharedWidgetStore.shared.updatePinnedETAs(existing, forceReload: true)

        #if os(iOS) && canImport(ActivityKit)
        BackgroundRefreshManager.shared.scheduleNextRefresh(afterSeconds: 60)
        activityGeneration += 1
        let gen = activityGeneration
        activityTask?.cancel()
        activityTask = Task {
            await endAllActivities()
            guard !Task.isCancelled, self.activityGeneration == gen else { return }
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            let attributes = BusLiveActivityAttributes(
                route: info.route,
                operatorRaw: info.busOperator.rawValue,
                operatorName: info.busOperator.displayName,
                stopId: info.stopId,
                stopName: info.stopName,
                destination: info.destination,
                direction: info.direction,
                lineColorHex: context.lineColorHex
            )
            let state = BusLiveActivityAttributes.ContentState(
                etaDate: info.etaDate,
                secondaryETADates: info.secondaryETADates,
                remarks: info.remarks,
                isNavigationMode: false,
                lastRefreshedAt: Date()
            )
            let content = ActivityContent(state: state, staleDate: info.etaDate.addingTimeInterval(120))
            let created = try? Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            if self.activityGeneration == gen {
                currentActivity = created
            } else if let created {
                await created.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    /// Starts or updates a navigation-mode Live Activity displaying onboard stop progress, drop-off stop, and MTR car/exit hints.
    public func startOrUpdateNavigationActivity(
        leg: TripLeg,
        stopsRemaining: Int?,
        eta: BusETA?,
        backupETAs: [BusETA] = []
    ) {
        let primaryDate = eta?.etaDate ?? leg.nextDepartureDate ?? Date().addingTimeInterval(TimeInterval(max(1, leg.estimatedRideMinutes) * 60))
        let backups = backupETAs.compactMap(\.etaDate).filter { $0 > primaryDate.addingTimeInterval(30) }.prefix(2).map { $0 }
        let carriageHint = leg.mtrCarriageAdvice?.shortCarLabel
        let exitHint = leg.mtrRecommendedExit?.shortTitle ?? leg.mtrCarriageAdvice?.exitInfo?.shortTitle

        let mins = max(0, Int(floor(primaryDate.timeIntervalSinceNow / 60.0)))
        if let rem = stopsRemaining {
            menuBarTitle = "\(leg.routeCode) • \(rem) stops"
        } else {
            menuBarTitle = mins == 0 ? "\(leg.routeCode) • Now" : "\(leg.routeCode) • \(mins)m"
        }

        #if os(iOS) && canImport(ActivityKit)
        Task {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            let state = BusLiveActivityAttributes.ContentState(
                etaDate: primaryDate,
                secondaryETADates: backups,
                remarks: leg.alightingStop.localizedName,
                isNavigationMode: true,
                stopsRemaining: stopsRemaining,
                totalStops: max(1, leg.stopCount),
                alightingStopName: leg.alightingStop.localizedName,
                carriageHint: carriageHint,
                exitHint: exitHint,
                lastRefreshedAt: Date()
            )
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(180))

            if let existing = currentActivity ?? Activity<BusLiveActivityAttributes>.activities.first,
               existing.attributes.route == leg.routeCode && existing.attributes.operatorRaw == leg.busOperator.rawValue {
                await existing.update(content)
                currentActivity = existing
            } else {
                await endAllActivities()
                let attributes = BusLiveActivityAttributes(
                    route: leg.routeCode,
                    operatorRaw: leg.busOperator.rawValue,
                    operatorName: leg.busOperator.displayName,
                    stopId: leg.boardingStop.stopId,
                    stopName: leg.boardingStop.localizedName,
                    destination: leg.alightingStop.localizedName,
                    direction: "",
                    lineColorHex: leg.busOperator == .mtr ? Self.mtrLineHex(leg.routeCode) : nil
                )
                currentActivity = try? Activity.request(
                    attributes: attributes,
                    content: content,
                    pushType: nil
                )
            }
        }
        #endif
    }

    /// Re-fetches live ETAs from the API and updates the active Lock Screen Live Activity (`BGAppRefreshTask`).
    public func refreshActiveLiveActivityFromAPI() async {
        guard let ctx = SharedWidgetStore.shared.loadTrackedActivityContext(),
              let op = BusOperator(rawValue: ctx.operatorRaw) else {
            return
        }
        let dummyStop = BusStop(
            stopId: ctx.stopId,
            busOperator: op,
            nameEN: ctx.stopName,
            nameTC: ctx.stopName,
            latitude: 0,
            longitude: 0
        )
        guard let etas = try? await BusAPIService.shared.fetchETAs(for: dummyStop) else { return }
        let matching = etas.filter {
            $0.busOperator == op && $0.route == ctx.route && ($0.direction == ctx.direction || ctx.direction.isEmpty) && $0.etaDate != nil
        }
        guard let first = matching.first, let firstDate = first.etaDate else { return }
        let backups = matching.dropFirst().compactMap(\.etaDate).prefix(2).map { $0 }

        #if os(iOS) && canImport(ActivityKit)
        for activity in Activity<BusLiveActivityAttributes>.activities where activity.attributes.route == ctx.route {
            let state = BusLiveActivityAttributes.ContentState(
                etaDate: firstDate,
                secondaryETADates: backups,
                remarks: first.localizedRemarks,
                isNavigationMode: activity.content.state.isNavigationMode,
                stopsRemaining: activity.content.state.stopsRemaining,
                totalStops: activity.content.state.totalStops,
                alightingStopName: activity.content.state.alightingStopName,
                carriageHint: activity.content.state.carriageHint,
                exitHint: activity.content.state.exitHint,
                lastRefreshedAt: Date()
            )
            let content = ActivityContent(state: state, staleDate: firstDate.addingTimeInterval(120))
            await activity.update(content)
        }
        #endif
    }

    public func stopTracking() {
        countdownTask?.cancel()
        countdownTask = nil
        activityGeneration += 1
        activityTask?.cancel()
        trackedBus = nil
        menuBarTitle = "HKBus"
        SharedWidgetStore.shared.clearTrackedActivityContext()
        #if os(iOS) && canImport(ActivityKit)
        activityTask = Task {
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
        let secsLeft = tracked.etaDate.timeIntervalSinceNow
        // Auto-expire stale tracked departures (>2 min past ETA) so menu bar doesn't show "101 • Now" forever
        if secsLeft < -120 {
            stopTracking()
            return
        }
        let mins = max(0, Int(floor(secsLeft / 60.0)))
        menuBarTitle = mins == 0 ? "\(tracked.route) • Now" : "\(tracked.route) • \(mins)m"
    }

    private static func mtrLineHex(_ code: String) -> String? {
        switch code {
        case "TWL": return "E6241F"
        case "ISL": return "0073C7"
        case "KTL": return "009E4A"
        case "TML": return "94521A"
        case "EAL": return "59B3E6"
        case "TCL": return "F28521"
        case "TKL": return "7A4096"
        case "SIL": return "ABC71F"
        case "AEL": return "00878A"
        case "DRL": return "EB6EA6"
        default: return nil
        }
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
