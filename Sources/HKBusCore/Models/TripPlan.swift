import CoreLocation
import Foundation

/// Sorting preference for multi-leg trip itineraries.
public enum TripSortOption: String, CaseIterable, Identifiable, Sendable {
    case fastest
    case leastWalk
    case fewestTransfers
    case cheapest

    public var id: String { rawValue }

    public var localizedTitle: String {
        switch self {
        case .fastest:
            return LocalizationHelper.text(en: "Fastest", tc: "最快")
        case .leastWalk:
            return LocalizationHelper.text(en: "Least Walk", tc: "最少步行")
        case .fewestTransfers:
            return LocalizationHelper.text(en: "Fewest Transfers", tc: "最少轉乘")
        case .cheapest:
            return LocalizationHelper.text(en: "Cheapest", tc: "最平車費")
        }
    }

    public var icon: String {
        switch self {
        case .fastest: return "bolt.fill"
        case .leastWalk: return "figure.walk"
        case .fewestTransfers: return "arrow.triangle.swap"
        case .cheapest: return "dollarsign.circle.fill"
        }
    }
}

/// A single transit leg in a multi-leg trip (e.g. KMB, Citybus, GMB, MTR Heavy Rail, or MTR Light Rail).
public struct TripLeg: Identifiable, Hashable, Sendable {
    public let id: String
    public let busOperator: BusOperator
    public let routeCode: String
    public let displayRouteName: String
    public let boardingStop: BusStop
    public let alightingStop: BusStop
    public let stopCount: Int
    public let stopCoordinates: [BusStop]
    public let estimatedRideMinutes: Int
    public var liveWaitMinutes: Int?
    public var nextDepartureDate: Date?
    public var serviceHours: String?
    public var estimatedFareHKD: Double?
    public var alternativeRoutes: [String]
    public var direction: String = ""
    public var terminusEN: String = ""
    public var terminusTC: String = ""
    public var mtrCarriageAdvice: MTRCarriageAdvice? = nil
    public var mtrRecommendedExit: MTRExitInfo? = nil
    public var roadPolyline: [RoutePoint] = []

    public init(
        id: String,
        busOperator: BusOperator,
        routeCode: String,
        displayRouteName: String,
        boardingStop: BusStop,
        alightingStop: BusStop,
        stopCount: Int,
        stopCoordinates: [BusStop] = [],
        estimatedRideMinutes: Int,
        liveWaitMinutes: Int? = nil,
        nextDepartureDate: Date? = nil,
        serviceHours: String? = nil,
        estimatedFareHKD: Double? = nil,
        alternativeRoutes: [String] = [],
        direction: String = "",
        terminusEN: String = "",
        terminusTC: String = "",
        mtrCarriageAdvice: MTRCarriageAdvice? = nil,
        mtrRecommendedExit: MTRExitInfo? = nil,
        roadPolyline: [RoutePoint] = []
    ) {
        self.id = id
        self.busOperator = busOperator
        self.routeCode = routeCode
        self.displayRouteName = displayRouteName
        self.boardingStop = boardingStop
        self.alightingStop = alightingStop
        self.stopCount = stopCount
        self.stopCoordinates = stopCoordinates
        self.estimatedRideMinutes = estimatedRideMinutes
        self.liveWaitMinutes = liveWaitMinutes
        self.nextDepartureDate = nextDepartureDate
        self.serviceHours = serviceHours
        self.estimatedFareHKD = estimatedFareHKD
        self.alternativeRoutes = alternativeRoutes
        self.direction = direction
        self.terminusEN = terminusEN
        self.terminusTC = terminusTC
        self.mtrCarriageAdvice = mtrCarriageAdvice
        self.mtrRecommendedExit = mtrRecommendedExit
        self.roadPolyline = roadPolyline
    }

    public var formattedFare: String? {
        guard let fare = estimatedFareHKD, fare > 0 else { return nil }
        return String(format: "~$%.1f", fare)
    }
}

/// Lightweight `Hashable` + `Sendable` coordinate point for MapKit walking polylines.
public struct RoutePoint: Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    public init(coordinate: CLLocationCoordinate2D) {
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
    }
}

/// Complete A-to-B itinerary supporting 0 (walk-only) or 1 to 4 transit legs (e.g. `Bus → MTR → Bus → Light Rail`).
public struct TripItinerary: Identifiable, Hashable, Sendable {
    public let id: String
    public let originCoordinate: CLLocationCoordinate2D
    public let destinationCoordinate: CLLocationCoordinate2D
    public let destinationName: String
    public var legs: [TripLeg]
    public var initialWalkMeters: Double
    public var initialWalkMinutes: Int
    public var initialWalkPath: [RoutePoint] = []
    public var transferWalkMeters: [Double]
    public var transferWalkPaths: [[RoutePoint]] = []
    public var finalWalkMeters: Double
    public var finalWalkMinutes: Int
    public var finalWalkPath: [RoutePoint] = []
    public var totalMinutes: Int
    public var totalEstimatedFareHKD: Double = 0
    public var recommendationReason: String? = nil
    public var verificationBadges: [String]
    public var warningNote: String?
    public var missingETANote: String? = nil
    public var isLiveVerified: Bool
    public var trafficAlerts: [TrafficAlert] = []

    public var summaryChain: String {
        if legs.isEmpty {
            return LocalizationHelper.text(en: "Walk Directly", tc: "直接步行")
        }
        return legs.map { "\($0.busOperator.displayName) \($0.routeCode)" }.joined(separator: " → ")
    }

    public var transferCount: Int {
        max(0, legs.count - 1)
    }

    public var totalWalkMeters: Double {
        initialWalkMeters + transferWalkMeters.reduce(0, +) + finalWalkMeters
    }

    public var formattedTotalFare: String? {
        guard !legs.isEmpty, totalEstimatedFareHKD > 0 else { return nil }
        return LocalizationHelper.text(
            en: String(format: "~$%.1f", totalEstimatedFareHKD),
            tc: String(format: "約 $%.1f", totalEstimatedFareHKD)
        )
    }

    public static func == (lhs: TripItinerary, rhs: TripItinerary) -> Bool {
        lhs.id == rhs.id && lhs.totalMinutes == rhs.totalMinutes && lhs.legs == rhs.legs
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(totalMinutes)
        hasher.combine(legs)
    }
}
