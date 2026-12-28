import CoreLocation
import Foundation

/// Identifies a single operator's stop entry inside a (possibly merged) `BusStop`.
public struct BusStopMember: Codable, Hashable, Sendable {
    public let stopId: String
    public let busOperator: BusOperator

    public init(stopId: String, busOperator: BusOperator) {
        self.stopId = stopId
        self.busOperator = busOperator
    }
}

/// Unified bus/transit stop model shared across KMB, Citybus, GMB, and MTR.
/// A physical bus stop served by both KMB and Citybus can be merged into one `BusStop` with two `members`.
public struct BusStop: Identifiable, Codable, Hashable, Sendable {
    /// Unique composite identifier. For merged stops, includes all member IDs.
    public var id: String {
        if members.count > 1 {
            return members.map { "\($0.busOperator.rawValue):\($0.stopId)" }.joined(separator: "+")
        }
        return "\(busOperator.rawValue):\(stopId)"
    }

    public let stopId: String
    public let busOperator: BusOperator
    public let nameEN: String
    public let nameTC: String
    public let latitude: Double
    public let longitude: Double
    public let members: [BusStopMember]

    /// All distinct operators serving this stop (e.g. `[.kmb, .citybus]` for merged stops).
    public var operators: [BusOperator] {
        var seen = Set<BusOperator>()
        var result: [BusOperator] = []
        for m in members where seen.insert(m.busOperator).inserted {
            result.append(m.busOperator)
        }
        return result.isEmpty ? [busOperator] : result
    }

    public var isCombinedBusStop: Bool {
        operators.count > 1
    }

    public init(
        stopId: String,
        busOperator: BusOperator,
        nameEN: String,
        nameTC: String,
        latitude: Double,
        longitude: Double,
        members: [BusStopMember]? = nil
    ) {
        self.stopId = stopId
        self.busOperator = busOperator
        self.nameEN = nameEN
        self.nameTC = nameTC
        self.latitude = latitude
        self.longitude = longitude
        self.members = members ?? [BusStopMember(stopId: stopId, busOperator: busOperator)]
    }

    private enum CodingKeys: String, CodingKey {
        case stopId, busOperator, nameEN, nameTC, latitude, longitude, members
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let stopId = try c.decode(String.self, forKey: .stopId)
        let busOperator = try c.decode(BusOperator.self, forKey: .busOperator)
        self.stopId = stopId
        self.busOperator = busOperator
        self.nameEN = try c.decode(String.self, forKey: .nameEN)
        self.nameTC = try c.decode(String.self, forKey: .nameTC)
        self.latitude = try c.decode(Double.self, forKey: .latitude)
        self.longitude = try c.decode(Double.self, forKey: .longitude)
        self.members = try c.decodeIfPresent([BusStopMember].self, forKey: .members)
            ?? [BusStopMember(stopId: stopId, busOperator: busOperator)]
    }

    /// Returns the stop name in Traditional Chinese if the system language is Traditional Chinese,
    /// falling back to English if unavailable.
    public var localizedName: String {
        if LocalizationHelper.isTraditionalChinese, !nameTC.trimmingCharacters(in: .whitespaces).isEmpty {
            return nameTC
        }
        return nameEN.isEmpty ? nameTC : nameEN
    }

    /// Secondary subtitle showing the alternate language name for easy recognition.
    public var alternateName: String {
        LocalizationHelper.isTraditionalChinese ? nameEN : nameTC
    }

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    public var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }
}

// MARK: - Raw API DTOs

/// KMB `/v1/transport/kmb/stop` response wrapper.
public struct KMBStopListResponse: Codable, Sendable {
    public let data: [RawStopDTO]
}

/// Citybus `/v2/transport/citybus/stop/{stop_id}` response wrapper.
public struct CitybusSingleStopResponse: Codable, Sendable {
    public let data: RawStopDTO
}

/// Shared raw stop DTO matching both KMB and Citybus JSON schemas.
/// Note: Both APIs encode `lat` and `long` as JSON strings (e.g. `"22.345415"`).
public struct RawStopDTO: Codable, Sendable {
    public let stop: String
    public let name_en: String
    public let name_tc: String
    public let lat: String
    public let long: String

    public func toBusStop(operator busOperator: BusOperator) -> BusStop? {
        guard let latDouble = Double(lat),
              let lonDouble = Double(long),
              (-90...90).contains(latDouble),
              (-180...180).contains(lonDouble) else {
            return nil
        }
        return BusStop(
            stopId: stop,
            busOperator: busOperator,
            nameEN: name_en,
            nameTC: name_tc,
            latitude: latDouble,
            longitude: lonDouble
        )
    }
}
