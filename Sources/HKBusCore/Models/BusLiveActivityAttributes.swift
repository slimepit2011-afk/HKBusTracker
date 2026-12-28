import Foundation

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

/// Shared `ActivityAttributes` between the iOS app and `HKBusWidgetExtension`
/// for displaying a rich live transit countdown (with backup ETAs, operator brand colors,
/// active `導航` progress bar, and MTR carriage/exit hints) on the Lock Screen & Dynamic Island.
public struct BusLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var etaDate: Date
        public var secondaryETADates: [Date]
        public var remarks: String
        public var isNavigationMode: Bool
        public var stopsRemaining: Int?
        public var totalStops: Int?
        public var alightingStopName: String?
        public var carriageHint: String?
        public var exitHint: String?
        public var lastRefreshedAt: Date

        public init(
            etaDate: Date,
            secondaryETADates: [Date] = [],
            remarks: String = "",
            isNavigationMode: Bool = false,
            stopsRemaining: Int? = nil,
            totalStops: Int? = nil,
            alightingStopName: String? = nil,
            carriageHint: String? = nil,
            exitHint: String? = nil,
            lastRefreshedAt: Date = Date()
        ) {
            self.etaDate = etaDate
            self.secondaryETADates = secondaryETADates
            self.remarks = remarks
            self.isNavigationMode = isNavigationMode
            self.stopsRemaining = stopsRemaining
            self.totalStops = totalStops
            self.alightingStopName = alightingStopName
            self.carriageHint = carriageHint
            self.exitHint = exitHint
            self.lastRefreshedAt = lastRefreshedAt
        }
    }

    public var route: String
    public var operatorRaw: String
    public var operatorName: String
    public var stopId: String
    public var stopName: String
    public var destination: String
    public var direction: String
    public var lineColorHex: String?

    public init(
        route: String,
        operatorRaw: String = "KMB",
        operatorName: String,
        stopId: String = "",
        stopName: String,
        destination: String,
        direction: String = "",
        lineColorHex: String? = nil
    ) {
        self.route = route
        self.operatorRaw = operatorRaw
        self.operatorName = operatorName
        self.stopId = stopId
        self.stopName = stopName
        self.destination = destination
        self.direction = direction
        self.lineColorHex = lineColorHex
    }
}
#endif
