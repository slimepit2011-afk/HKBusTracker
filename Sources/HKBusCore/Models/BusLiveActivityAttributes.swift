import Foundation

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

/// Shared `ActivityAttributes` between the iOS app and `HKBusWidgetExtension`
/// for displaying a live bus/MTR/minibus countdown on the iPhone Lock Screen & Dynamic Island.
public struct BusLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var etaDate: Date
        public var remarks: String

        public init(etaDate: Date, remarks: String) {
            self.etaDate = etaDate
            self.remarks = remarks
        }
    }

    public var route: String
    public var operatorName: String
    public var stopName: String
    public var destination: String

    public init(route: String, operatorName: String, stopName: String, destination: String) {
        self.route = route
        self.operatorName = operatorName
        self.stopName = stopName
        self.destination = destination
    }
}
#endif
