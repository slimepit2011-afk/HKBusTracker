import Foundation
import SwiftUI

/// Live traffic or transit disruption alert parsed from Hong Kong Transport Department Special Traffic News XML.
public struct TrafficAlert: Identifiable, Codable, Hashable, Sendable {
    public enum Severity: String, Codable, Hashable, Sendable {
        case high   // Rail disruption, full road closure, typhoon/rainstorm suspension, flooding
        case medium // Lane closure, traffic accident, diversion
        case low    // General advisory / busy traffic

        public var color: Color {
            switch self {
            case .high: return .red
            case .medium: return .orange
            case .low: return .blue
            }
        }

        public var label: String {
            switch self {
            case .high: return LocalizationHelper.text(en: "Severe", tc: "嚴重")
            case .medium: return LocalizationHelper.text(en: "Delay", tc: "受阻")
            case .low: return LocalizationHelper.text(en: "Advisory", tc: "提示")
            }
        }
    }

    public let id: String
    public let incidentNumber: String
    public let headingEN: String
    public let headingCN: String
    public let detailEN: String
    public let detailCN: String
    public let locationEN: String
    public let locationCN: String
    public let directionEN: String
    public let directionCN: String
    public let contentEN: String
    public let contentCN: String
    public let statusEN: String
    public let statusCN: String
    public let announcementDate: Date?
    public let latitude: Double?
    public let longitude: Double?
    public let affectedMTRLines: [String]
    public let affectedRoutes: [String]
    public let affectedCorridors: [String]
    public let severity: Severity

    public init(
        id: String,
        incidentNumber: String,
        headingEN: String,
        headingCN: String,
        detailEN: String,
        detailCN: String,
        locationEN: String,
        locationCN: String,
        directionEN: String,
        directionCN: String,
        contentEN: String,
        contentCN: String,
        statusEN: String,
        statusCN: String,
        announcementDate: Date?,
        latitude: Double? = nil,
        longitude: Double? = nil,
        affectedMTRLines: [String] = [],
        affectedRoutes: [String] = [],
        affectedCorridors: [String] = [],
        severity: Severity = .medium
    ) {
        self.id = id
        self.incidentNumber = incidentNumber
        self.headingEN = headingEN
        self.headingCN = headingCN
        self.detailEN = detailEN
        self.detailCN = detailCN
        self.locationEN = locationEN
        self.locationCN = locationCN
        self.directionEN = directionEN
        self.directionCN = directionCN
        self.contentEN = contentEN
        self.contentCN = contentCN
        self.statusEN = statusEN
        self.statusCN = statusCN
        self.announcementDate = announcementDate
        self.latitude = latitude
        self.longitude = longitude
        self.affectedMTRLines = affectedMTRLines
        self.affectedRoutes = affectedRoutes
        self.affectedCorridors = affectedCorridors
        self.severity = severity
    }

    public var localizedHeading: String {
        if LocalizationHelper.isTraditionalChinese, !headingCN.isEmpty { return headingCN }
        return headingEN.isEmpty ? headingCN : headingEN
    }

    public var localizedDetail: String {
        if LocalizationHelper.isTraditionalChinese, !detailCN.isEmpty { return detailCN }
        return detailEN.isEmpty ? detailCN : detailEN
    }

    public var localizedLocation: String {
        if LocalizationHelper.isTraditionalChinese, !locationCN.isEmpty { return locationCN }
        return locationEN.isEmpty ? locationCN : locationEN
    }

    public var localizedContent: String {
        if LocalizationHelper.isTraditionalChinese, !contentCN.isEmpty { return contentCN }
        return contentEN.isEmpty ? contentCN : contentEN
    }
}
