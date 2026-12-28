import Foundation
import SwiftUI

/// Supported Hong Kong transit operators (KMB, Citybus, Green Minibus, MTR Heavy Rail, MTR Light Rail).
public enum BusOperator: String, Codable, CaseIterable, Sendable, Hashable {
    case kmb = "KMB"
    case citybus = "CTB"
    case gmb = "GMB"
    case mtr = "MTR"
    case lrt = "LRT"

    /// Localized display name for the operator.
    public var displayName: String {
        switch self {
        case .kmb:
            return LocalizationHelper.isTraditionalChinese ? "九巴" : "KMB"
        case .citybus:
            return LocalizationHelper.isTraditionalChinese ? "城巴" : "Citybus"
        case .gmb:
            return LocalizationHelper.isTraditionalChinese ? "小巴" : "Minibus"
        case .mtr:
            return LocalizationHelper.isTraditionalChinese ? "港鐵" : "MTR"
        case .lrt:
            return LocalizationHelper.isTraditionalChinese ? "輕鐵" : "Light Rail"
        }
    }

    /// SF Symbol tailored to each Hong Kong transit vehicle type.
    public var symbolName: String {
        switch self {
        case .kmb, .citybus:
            return "bus.doubledecker.fill"
        case .gmb:
            return "bus.fill"
        case .mtr:
            return "tram.fill.tunnel"
        case .lrt:
            return "tram.fill"
        }
    }

    /// Distinct pin color for MapKit annotations.
    /// KMB uses crimson red, Citybus uses amber gold, GMB uses emerald green, MTR uses plum purple, Light Rail uses teal cyan.
    public var pinColor: Color {
        switch self {
        case .kmb:
            return Color(red: 0.86, green: 0.13, blue: 0.16)
        case .citybus:
            return Color(red: 0.96, green: 0.66, blue: 0.04)
        case .gmb:
            return Color(red: 0.11, green: 0.64, blue: 0.31)
        case .mtr:
            return Color(red: 0.58, green: 0.12, blue: 0.44)
        case .lrt:
            return Color(red: 0.04, green: 0.56, blue: 0.66)
        }
    }

    /// Secondary badge accent color.
    public var badgeTextColor: Color {
        switch self {
        case .kmb, .gmb, .mtr, .lrt: return .white
        case .citybus: return .black
        }
    }
}
