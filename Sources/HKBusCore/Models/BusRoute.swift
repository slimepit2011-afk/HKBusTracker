import Foundation

/// Unified bus/minibus route model with optional daily first/last bus times.
public struct BusRoute: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let busOperator: BusOperator
    public let routeCode: String
    public let direction: String       // KMB: "O"/"I", CTB: "outbound"/"inbound", GMB: "1"/"2"
    public let serviceType: String     // KMB: "1", etc.
    public let originEN: String
    public let originTC: String
    public let destEN: String
    public let destTC: String
    public var firstBusTime: String?   // e.g. "05:35"
    public var lastBusTime: String?    // e.g. "00:05"
    public var fullFareHKD: Double?    // e.g. 6.7
    public let gmbRouteId: Int?
    public let gmbRegion: String?

    public init(
        id: String,
        busOperator: BusOperator,
        routeCode: String,
        direction: String,
        serviceType: String = "1",
        originEN: String,
        originTC: String,
        destEN: String,
        destTC: String,
        firstBusTime: String? = nil,
        lastBusTime: String? = nil,
        fullFareHKD: Double? = nil,
        gmbRouteId: Int? = nil,
        gmbRegion: String? = nil
    ) {
        self.id = id
        self.busOperator = busOperator
        self.routeCode = routeCode
        self.direction = direction
        self.serviceType = serviceType
        self.originEN = originEN
        self.originTC = originTC
        self.destEN = destEN
        self.destTC = destTC
        self.firstBusTime = firstBusTime
        self.lastBusTime = lastBusTime
        self.fullFareHKD = fullFareHKD
        self.gmbRouteId = gmbRouteId
        self.gmbRegion = gmbRegion
    }

    public var localizedOrigin: String {
        if LocalizationHelper.isTraditionalChinese, !originTC.isEmpty { return originTC }
        return originEN.isEmpty ? originTC : originEN
    }

    public var localizedDestination: String {
        if LocalizationHelper.isTraditionalChinese, !destTC.isEmpty { return destTC }
        return destEN.isEmpty ? destTC : destEN
    }

    /// Formatted first/last bus summary, normalizing post-midnight GTFS hours (`"24:45"` -> `"00:45"`).
    public var formattedServiceHours: String? {
        guard let first = firstBusTime, let last = lastBusTime else { return nil }
        let normFirst = Self.normalizeClockText(first)
        let normLast = Self.normalizeClockText(last)
        return LocalizationHelper.text(
            en: "First \(normFirst) • Last \(normLast)",
            tc: "頭班 \(normFirst) • 尾班 \(normLast)"
        )
    }

    private static func normalizeClockText(_ raw: String) -> String {
        let parts = raw.prefix(5).split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else {
            return raw
        }
        return String(format: "%02d:%02d", h % 24, m)
    }

    /// Formatted Octopus full fare badge, e.g. "$6.7".
    public var formattedFare: String? {
        guard let fare = fullFareHKD, fare > 0 else { return nil }
        return String(format: "$%.1f", fare)
    }
}

// MARK: - KMB Route & Route-Stop DTOs

public struct KMBRouteListResponse: Codable, Sendable {
    public let data: [KMBRouteDTO]
}

public struct KMBRouteDTO: Codable, Sendable {
    public let route: String
    public let bound: String
    public let service_type: String
    public let orig_en: String
    public let orig_tc: String
    public let dest_en: String
    public let dest_tc: String

    public func toBusRoute() -> BusRoute {
        BusRoute(
            id: "KMB:\(route):\(bound):\(service_type)",
            busOperator: .kmb,
            routeCode: route,
            direction: bound,
            serviceType: service_type,
            originEN: orig_en,
            originTC: orig_tc,
            destEN: dest_en,
            destTC: dest_tc
        )
    }
}

public struct KMBRouteStopResponse: Codable, Sendable {
    public let data: [KMBRouteStopItemDTO]
}

public struct KMBRouteStopItemDTO: Codable, Sendable {
    public let stop: String
    public let seq: String
}

// MARK: - Citybus Full Route DTOs

public struct CitybusFullRouteListResponse: Codable, Sendable {
    public let data: [CitybusFullRouteDTO]
}

public struct CitybusFullRouteDTO: Codable, Sendable {
    public let route: String
    public let orig_en: String
    public let orig_tc: String
    public let dest_en: String
    public let dest_tc: String
}

// MARK: - Green Minibus (GMB / 小巴) DTOs

public struct GMBRegionalRoutesResponse: Codable, Sendable {
    public let data: GMBRegionalRoutesData
}

public struct GMBRegionalRoutesData: Codable, Sendable {
    public let routes: [String]
}

public struct GMBRouteDetailResponse: Codable, Sendable {
    public let data: [GMBRouteDetailDTO]
}

public struct GMBRouteDetailDTO: Codable, Sendable {
    public let route_id: Int
    public let region: String
    public let route_code: String
    public let directions: [GMBDirectionDTO]
}

public struct GMBDirectionDTO: Codable, Sendable {
    public let route_seq: Int
    public let orig_tc: String
    public let orig_en: String
    public let dest_tc: String
    public let dest_en: String
    public let headways: [GMBHeadwayDTO]?
}

public struct GMBHeadwayDTO: Codable, Sendable {
    public let weekdays: [Bool]?
    public let public_holiday: Bool?
    public let start_time: String?
    public let end_time: String?
}

public struct GMBRouteStopResponse: Codable, Sendable {
    public let data: GMBRouteStopData
}

public struct GMBRouteStopData: Codable, Sendable {
    public let route_stops: [GMBRouteStopItemDTO]
}

public struct GMBRouteStopItemDTO: Codable, Sendable {
    public let stop_seq: Int
    public let stop_id: Int
    public let name_tc: String
    public let name_en: String
}

public struct GMBStopDetailResponse: Codable, Sendable {
    public let data: GMBStopDetailData
}

public struct GMBStopDetailData: Codable, Sendable {
    public let coordinates: GMBCoordinatesDTO
}

public struct GMBCoordinatesDTO: Codable, Sendable {
    public let wgs84: GMBWGS84DTO
}

public struct GMBWGS84DTO: Codable, Sendable {
    public let latitude: Double
    public let longitude: Double
}

public struct GMBRouteMeta: Codable, Sendable {
    public let routeId: Int
    public let routeCode: String
    public let destEN: String
    public let destTC: String
    public let routeSeq: Int
}

public struct GMBEtaStopResponse: Codable, Sendable {
    public let data: [GMBEtaRouteEntryDTO]
}

public struct GMBEtaRouteEntryDTO: Codable, Sendable {
    public let route_id: Int
    public let route_seq: Int
    public let stop_seq: Int
    public let enabled: Bool?
    public let eta: [GMBEtaItemDTO]?
}

public struct GMBEtaItemDTO: Codable, Sendable {
    public let eta_seq: Int?
    public let diff: Int?
    public let timestamp: String?
    public let remarks_tc: String?
    public let remarks_en: String?
}
