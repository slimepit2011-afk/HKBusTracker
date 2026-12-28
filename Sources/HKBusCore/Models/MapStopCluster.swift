import CoreLocation
import Foundation
import MapKit

/// A clustered group of nearby transit stops displayed as a sleek count badge when zoomed out.
public struct MapStopCluster: Identifiable, Hashable, Sendable {
    public let id: String
    public let latitude: Double
    public let longitude: Double
    public let stops: [BusStop]
    public let dominantOperator: BusOperator
    public let minLat: Double
    public let maxLat: Double
    public let minLon: Double
    public let maxLon: Double

    public var count: Int { stops.count }

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Region to animate the map camera to when the user taps this cluster.
    public var boundingRegion: MKCoordinateRegion {
        let latSpan = max(0.008, (maxLat - minLat) * 1.45)
        let lonSpan = max(0.008, (maxLon - minLon) * 1.45)
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2.0, longitude: (minLon + maxLon) / 2.0),
            span: MKCoordinateSpan(latitudeDelta: latSpan, longitudeDelta: lonSpan)
        )
    }

    public init(id: String, stops: [BusStop]) {
        self.id = id
        self.stops = stops
        let sumLat = stops.reduce(0.0) { $0 + $1.latitude }
        let sumLon = stops.reduce(0.0) { $0 + $1.longitude }
        self.latitude = sumLat / Double(max(1, stops.count))
        self.longitude = sumLon / Double(max(1, stops.count))
        self.minLat = stops.map(\.latitude).min() ?? self.latitude
        self.maxLat = stops.map(\.latitude).max() ?? self.latitude
        self.minLon = stops.map(\.longitude).min() ?? self.longitude
        self.maxLon = stops.map(\.longitude).max() ?? self.longitude

        var counts: [BusOperator: Int] = [:]
        for s in stops {
            counts[s.busOperator, default: 0] += 1
        }
        // Prefer rail/ferry hub color if present, otherwise most frequent operator
        if counts[.mtr, default: 0] > 0 {
            self.dominantOperator = .mtr
        } else if counts[.lrt, default: 0] > 0 {
            self.dominantOperator = .lrt
        } else if counts[.ferry, default: 0] > 0 {
            self.dominantOperator = .ferry
        } else {
            self.dominantOperator = counts.max(by: { $0.value < $1.value })?.key ?? .kmb
        }
    }

    /// Clusters an array of stops into a screen-relative grid. Single-stop buckets stay individual pins.
    public static func cluster(
        stops: [BusStop],
        region: MKCoordinateRegion,
        gridDivisions: Double = 10.0
    ) -> (clusters: [MapStopCluster], singles: [BusStop]) {
        let cellLat = max(region.span.latitudeDelta / gridDivisions, 0.0012)
        let cellLon = max(region.span.longitudeDelta / gridDivisions, 0.0012)

        var buckets: [String: [BusStop]] = [:]
        buckets.reserveCapacity(120)

        for stop in stops {
            let r = Int(floor(stop.latitude / cellLat))
            let c = Int(floor(stop.longitude / cellLon))
            buckets["\(r):\(c)", default: []].append(stop)
        }

        var clusters: [MapStopCluster] = []
        var singles: [BusStop] = []

        for (key, group) in buckets {
            if group.count == 1, let single = group.first {
                singles.append(single)
            } else if group.count >= 2 {
                clusters.append(MapStopCluster(id: "CLUSTER:\(key):\(group.count)", stops: group))
            }
        }
        return (clusters, singles)
    }
}
