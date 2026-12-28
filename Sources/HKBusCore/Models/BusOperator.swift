import Foundation
import SwiftUI

/// Supported Hong Kong transit operators:
/// KMB, Citybus, GMB (Minibus), NLB (Lantau Bus), MTR Heavy Rail, MTR Light Rail, HK Tramways, and Ferries.
public enum BusOperator: String, Codable, CaseIterable, Sendable, Hashable {
    case kmb = "KMB"
    case citybus = "CTB"
    case gmb = "GMB"
    case nlb = "NLB"
    case mtr = "MTR"
    case lrt = "LRT"
    case tram = "TRAM"
    case ferry = "FERRY"

    /// Localized display name for the operator.
    public var displayName: String {
        switch self {
        case .kmb:
            return LocalizationHelper.isTraditionalChinese ? "九巴" : "KMB"
        case .citybus:
            return LocalizationHelper.isTraditionalChinese ? "城巴" : "Citybus"
        case .gmb:
            return LocalizationHelper.isTraditionalChinese ? "小巴" : "Minibus"
        case .nlb:
            return LocalizationHelper.isTraditionalChinese ? "大嶼山巴士" : "NLB"
        case .mtr:
            return LocalizationHelper.isTraditionalChinese ? "港鐵" : "MTR"
        case .lrt:
            return LocalizationHelper.isTraditionalChinese ? "輕鐵" : "Light Rail"
        case .tram:
            return LocalizationHelper.isTraditionalChinese ? "叮叮" : "Tram"
        case .ferry:
            return LocalizationHelper.isTraditionalChinese ? "渡輪" : "Ferry"
        }
    }

    /// SF Symbol tailored to each Hong Kong transit vehicle type.
    public var symbolName: String {
        switch self {
        case .kmb, .citybus:
            return "bus.doubledecker.fill"
        case .gmb, .nlb:
            return "bus.fill"
        case .mtr:
            return "tram.fill.tunnel"
        case .lrt, .tram:
            return "tram.fill"
        case .ferry:
            return "ferry.fill"
        }
    }

    /// Distinct pin color for MapKit annotations.
    public var pinColor: Color {
        switch self {
        case .kmb:
            return Color(red: 0.86, green: 0.13, blue: 0.16)
        case .citybus:
            return Color(red: 0.96, green: 0.66, blue: 0.04)
        case .gmb:
            return Color(red: 0.11, green: 0.64, blue: 0.31)
        case .nlb:
            return Color(red: 0.12, green: 0.45, blue: 0.85)
        case .mtr:
            return Color(red: 0.58, green: 0.12, blue: 0.44)
        case .lrt:
            return Color(red: 0.04, green: 0.56, blue: 0.66)
        case .tram:
            return Color(red: 0.05, green: 0.47, blue: 0.25)
        case .ferry:
            return Color(red: 0.06, green: 0.30, blue: 0.56)
        }
    }

    /// Secondary badge accent color.
    public var badgeTextColor: Color {
        switch self {
        case .kmb, .gmb, .nlb, .mtr, .lrt, .tram, .ferry: return .white
        case .citybus: return .black
        }
    }

    /// True for grade-separated / rail / water modes not blocked by ordinary road bus ETAs.
    public var isRailOrWater: Bool {
        switch self {
        case .mtr, .lrt, .tram, .ferry: return true
        case .kmb, .citybus, .gmb, .nlb: return false
        }
    }
}
