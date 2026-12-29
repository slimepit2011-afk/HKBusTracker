import Foundation
#if os(iOS) && canImport(WidgetKit)
import WidgetKit
#endif

/// Snapshot of a pinned/upcoming departure shared between the main app, widgets, and Siri App Intents.
public struct WidgetPinnedETA: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let busOperator: BusOperator
    public let route: String
    public let destinationEN: String
    public let destinationTC: String
    public let etaDate: Date
    public let secondaryETADates: [Date]
    public let stopId: String
    public let stopNameEN: String
    public let stopNameTC: String
    public let remarks: String

    public init(
        id: String,
        busOperator: BusOperator,
        route: String,
        destinationEN: String,
        destinationTC: String,
        etaDate: Date,
        secondaryETADates: [Date] = [],
        stopId: String,
        stopNameEN: String,
        stopNameTC: String,
        remarks: String = ""
    ) {
        self.id = id
        self.busOperator = busOperator
        self.route = route
        self.destinationEN = destinationEN
        self.destinationTC = destinationTC
        self.etaDate = etaDate
        self.secondaryETADates = secondaryETADates
        self.stopId = stopId
        self.stopNameEN = stopNameEN
        self.stopNameTC = stopNameTC
        self.remarks = remarks
    }

    public var localizedDestination: String {
        if LocalizationHelper.isTraditionalChinese, !destinationTC.isEmpty { return destinationTC }
        return destinationEN.isEmpty ? destinationTC : destinationEN
    }

    public var localizedStopName: String {
        if LocalizationHelper.isTraditionalChinese, !stopNameTC.isEmpty { return stopNameTC }
        return stopNameEN.isEmpty ? stopNameTC : stopNameEN
    }
}

/// Persisted Live Activity context so `BGAppRefreshTask` can keep ETAs accurate after process suspension.
public struct WidgetTrackedActivityContext: Codable, Hashable, Sendable {
    public let stopId: String
    public let operatorRaw: String
    public let route: String
    public let direction: String
    public let stopName: String
    public let destination: String
    public let lineColorHex: String?

    public init(
        stopId: String,
        operatorRaw: String,
        route: String,
        direction: String,
        stopName: String,
        destination: String,
        lineColorHex: String? = nil
    ) {
        self.stopId = stopId
        self.operatorRaw = operatorRaw
        self.route = route
        self.direction = direction
        self.stopName = stopName
        self.destination = destination
        self.lineColorHex = lineColorHex
    }
}

/// Compact snapshot stored in the shared App Group container (with safe fallback to `UserDefaults.standard`).
public struct WidgetSnapshot: Codable, Sendable {
    public var updatedAt: Date
    public var favoriteStops: [BusStop]
    public var pinnedETAs: [WidgetPinnedETA]
    public var homeName: String?
    public var workName: String?
    public var activeAlertCount: Int

    public init(
        updatedAt: Date = Date(),
        favoriteStops: [BusStop] = [],
        pinnedETAs: [WidgetPinnedETA] = [],
        homeName: String? = nil,
        workName: String? = nil,
        activeAlertCount: Int = 0
    ) {
        self.updatedAt = updatedAt
        self.favoriteStops = favoriteStops
        self.pinnedETAs = pinnedETAs
        self.homeName = homeName
        self.workName = workName
        self.activeAlertCount = activeAlertCount
    }
}

/// Cross-target persistence store bridging `HKBusTracker`, `HKBusWidgetExtension`, and `AppIntents`.
public final class SharedWidgetStore: @unchecked Sendable {
    public static let shared = SharedWidgetStore()
    public static let appGroupIdentifier = "group.com.hkbus.HKBusTracker"

    /// Shared App Group `UserDefaults` (with safe fallback to `.standard`).
    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    }

    /// Performs a one-time non-destructive migration of keys from `UserDefaults.standard`
    /// into `target` (typically the App Group suite) when `target` has no value yet.
    public static func migrateFromStandardIfNeeded(keys: [String], to target: UserDefaults) {
        let standard = UserDefaults.standard
        guard target !== standard else { return }
        for key in keys {
            if target.object(forKey: key) == nil, let existing = standard.object(forKey: key) {
                target.set(existing, forKey: key)
            }
        }
    }

    private let defaults: UserDefaults
    private let snapshotKey = "hkbus.widget.snapshot.v3"
    private let trackedContextKey = "hkbus.widget.trackedContext.v3"
    private let lock = NSLock()
    private static var lastTimelineReloadAt: Date = .distantPast

    public init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? Self.sharedDefaults
    }

    public func loadSnapshot() -> WidgetSnapshot {
        lock.lock()
        defer { lock.unlock() }
        guard let data = defaults.data(forKey: snapshotKey),
              let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return WidgetSnapshot()
        }
        return decoded
    }

    public func saveSnapshot(_ snapshot: WidgetSnapshot, reloadWidgets: Bool = true, forceReload: Bool = false) {
        lock.lock()
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: snapshotKey)
        }
        lock.unlock()
        if reloadWidgets {
            Self.reloadTimelines(force: forceReload)
        }
    }

    public func updateFavoriteStops(_ stops: [BusStop]) {
        var snap = loadSnapshot()
        snap.favoriteStops = Array(stops.prefix(6))
        snap.updatedAt = Date()
        saveSnapshot(snap, forceReload: true)
    }

    public func updatePinnedETAs(_ etas: [WidgetPinnedETA], forceReload: Bool = false) {
        var snap = loadSnapshot()
        snap.pinnedETAs = Array(etas.prefix(6))
        snap.updatedAt = Date()
        saveSnapshot(snap, forceReload: forceReload)
    }

    public func updateCommutePlaces(homeName: String?, workName: String?) {
        var snap = loadSnapshot()
        snap.homeName = homeName
        snap.workName = workName
        snap.updatedAt = Date()
        saveSnapshot(snap, forceReload: true)
    }

    public func updateAlertCount(_ count: Int) {
        var snap = loadSnapshot()
        guard snap.activeAlertCount != count else { return }
        snap.activeAlertCount = count
        snap.updatedAt = Date()
        saveSnapshot(snap, forceReload: false)
    }

    public func saveTrackedActivityContext(_ context: WidgetTrackedActivityContext) {
        lock.lock()
        defer { lock.unlock() }
        if let data = try? JSONEncoder().encode(context) {
            defaults.set(data, forKey: trackedContextKey)
        }
    }

    public func loadTrackedActivityContext() -> WidgetTrackedActivityContext? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = defaults.data(forKey: trackedContextKey),
              let decoded = try? JSONDecoder().decode(WidgetTrackedActivityContext.self, from: data) else {
            return nil
        }
        return decoded
    }

    public func clearTrackedActivityContext() {
        lock.lock()
        defer { lock.unlock() }
        defaults.removeObject(forKey: trackedContextKey)
    }

    /// Throttles passive WidgetKit reloads to once per 3 minutes to preserve daily budget.
    public static func reloadTimelines(force: Bool = false) {
        let now = Date()
        if !force && now.timeIntervalSince(lastTimelineReloadAt) < 180 {
            return
        }
        lastTimelineReloadAt = now
        #if os(iOS) && canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
