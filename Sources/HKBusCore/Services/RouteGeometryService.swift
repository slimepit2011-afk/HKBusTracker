import CoreLocation
import Foundation
import MapKit

/// Snaps road-based transit routes (KMB, Citybus, GMB, NLB) to real Hong Kong street geometry
/// using sampled `MKDirections` `.automobile` requests, with in-memory + disk caching and graceful fallback.
public actor RouteGeometryService {
    public static let shared = RouteGeometryService()

    private struct CachedPolyline: Codable {
        let lat: [Double]
        let lon: [Double]
    }

    private var memoryCache: [String: [RoutePoint]] = [:]
    private let cacheDirectory: URL

    public init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.cacheDirectory = base.appendingPathComponent("HKBusRoadGeometryV3", isDirectory: true)
    }

    /// Returns a smooth road-snapped polyline for road vehicles, or direct stop-to-stop geometry for rail/water.
    public func snapRoadPolyline(
        routeKey: String,
        stops: [BusStop],
        busOperator: BusOperator
    ) async -> [RoutePoint] {
        guard stops.count >= 2 else {
            return stops.map { RoutePoint(coordinate: $0.coordinate) }
        }

        // Rail and ferry modes don't travel on automobile roads.
        if busOperator.isRailOrWater {
            return stops.map { RoutePoint(coordinate: $0.coordinate) }
        }

        if let mem = memoryCache[routeKey] {
            return mem
        }
        if let disk = loadFromDisk(key: routeKey) {
            memoryCache[routeKey] = disk
            return disk
        }

        // Sample up to 8 evenly spaced anchor stops (always preserving first & last stop)
        let anchors = sampleAnchors(from: stops, maxCount: 8)
        let segmentPairs: [(Int, BusStop, BusStop)] = (0..<(anchors.count - 1)).map { i in
            (i, anchors[i], anchors[i + 1])
        }

        var segmentPoints: [Int: [RoutePoint]] = [:]
        await withTaskGroup(of: (Int, [RoutePoint]).self) { group in
            var iterator = segmentPairs.makeIterator()
            // Cap at 3 concurrent MKDirections calls to respect Apple Maps rate limits
            for _ in 0..<min(3, segmentPairs.count) {
                if let pair = iterator.next() {
                    group.addTask {
                        let pts = await Self.fetchRoadSegment(from: pair.1.coordinate, to: pair.2.coordinate)
                        return (pair.0, pts)
                    }
                }
            }
            while let result = await group.next() {
                segmentPoints[result.0] = result.1
                if let pair = iterator.next() {
                    group.addTask {
                        let pts = await Self.fetchRoadSegment(from: pair.1.coordinate, to: pair.2.coordinate)
                        return (pair.0, pts)
                    }
                }
            }
        }

        var stitched: [RoutePoint] = []
        for i in 0..<segmentPairs.count {
            let pts = segmentPoints[i] ?? [
                RoutePoint(coordinate: segmentPairs[i].1.coordinate),
                RoutePoint(coordinate: segmentPairs[i].2.coordinate)
            ]
            if i == 0 {
                stitched.append(contentsOf: pts)
            } else {
                stitched.append(contentsOf: pts.dropFirst())
            }
        }

        if stitched.count >= 2 {
            memoryCache[routeKey] = stitched
            saveToDisk(points: stitched, key: routeKey)
        }
        return stitched
    }

    private func sampleAnchors(from stops: [BusStop], maxCount: Int) -> [BusStop] {
        guard stops.count > maxCount else { return stops }
        var result: [BusStop] = []
        let step = Double(stops.count - 1) / Double(maxCount - 1)
        for i in 0..<maxCount {
            let idx = min(stops.count - 1, Int(round(Double(i) * step)))
            if result.last?.id != stops[idx].id {
                result.append(stops[idx])
            }
        }
        if result.last?.id != stops.last?.id, let last = stops.last {
            result.append(last)
        }
        return result
    }

    private static func fetchRoadSegment(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async -> [RoutePoint] {
        let fallback = [RoutePoint(coordinate: from), RoutePoint(coordinate: to)]
        let req = MKDirections.Request()
        req.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        req.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        req.transportType = .automobile
        guard let res = try? await MKDirections(request: req).calculate(),
              let route = res.routes.first else {
            return fallback
        }
        let count = route.polyline.pointCount
        let mapPoints = route.polyline.points()
        guard count >= 2 else { return fallback }

        // Downsample dense road polylines slightly to keep rendering silky smooth
        let strideStep = max(1, count / 45)
        var points: [RoutePoint] = []
        points.reserveCapacity(count / strideStep + 2)
        var i = 0
        while i < count {
            points.append(RoutePoint(coordinate: mapPoints[i].coordinate))
            i += strideStep
        }
        if i - strideStep != count - 1 {
            points.append(RoutePoint(coordinate: mapPoints[count - 1].coordinate))
        }
        return points
    }

    private func cacheFileURL(for key: String) -> URL {
        let safe = key.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        return cacheDirectory.appendingPathComponent("\(safe).json")
    }

    private func loadFromDisk(key: String) -> [RoutePoint]? {
        let url = cacheFileURL(for: key)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(CachedPolyline.self, from: data),
              decoded.lat.count == decoded.lon.count,
              decoded.lat.count >= 2 else {
            return nil
        }
        return zip(decoded.lat, decoded.lon).map {
            RoutePoint(coordinate: CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1))
        }
    }

    private func saveToDisk(points: [RoutePoint], key: String) {
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            let payload = CachedPolyline(lat: points.map(\.latitude), lon: points.map(\.longitude))
            let data = try JSONEncoder().encode(payload)
            try data.write(to: cacheFileURL(for: key), options: .atomic)
        } catch {}
    }
}
