import CoreLocation
import Foundation
import SwiftUI
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// A single active Hong Kong Observatory warning signal with its official HKO icon resource name.
public struct HKOWarningSignal: Identifiable, Equatable, Sendable {
    public let id: String          // e.g. "WCOLD", "WMSGNL", "WFIREY", "TC8NE"
    public let nameEN: String
    public let nameTC: String
    public let iconResourceName: String // e.g. "hko_warn_cold"

    public var localizedName: String {
        LocalizationHelper.isTraditionalChinese ? nameTC : nameEN
    }

    /// Official HKO warning icon filename mapped from `https://www.hko.gov.hk/tc/wservice/warning/details.htm`.
    public static func iconResource(forCode rawCode: String, statementKey: String = "") -> String {
        let code = rawCode.uppercased()
        switch code {
        case "TC1":    return "hko_warn_tc1"
        case "TC3":    return "hko_warn_tc3"
        case "TC8NE":  return "hko_warn_tc08ne"
        case "TC8NW":  return "hko_warn_tc08nw"
        case "TC8SE":  return "hko_warn_tc08se"
        case "TC8SW":  return "hko_warn_tc08sw"
        case "TC9":    return "hko_warn_tc09"
        case "TC10":   return "hko_warn_tc10"
        case "WRAINA": return "hko_warn_rainamber"
        case "WRAINR": return "hko_warn_rainred"
        case "WRAINB": return "hko_warn_rainblack"
        case "WTS":    return "hko_warn_ts"
        case "WFNTSA": return "hko_warn_northflood"
        case "WL":     return "hko_warn_ls"
        case "WMSGNL": return "hko_warn_sms"
        case "WFROST": return "hko_warn_frost"
        case "WFIREY": return "hko_warn_fireyellow"
        case "WFIRER": return "hko_warn_firered"
        case "WCOLD":  return "hko_warn_cold"
        case "WHOT":   return "hko_warn_hot"
        case "WTMW":   return "hko_warn_tsunami"
        default:
            switch statementKey.uppercased() {
            case "WCOLD":  return "hko_warn_cold"
            case "WHOT":   return "hko_warn_hot"
            case "WMSGNL": return "hko_warn_sms"
            case "WTS":    return "hko_warn_ts"
            case "WL":     return "hko_warn_ls"
            case "WFROST": return "hko_warn_frost"
            case "WFNTSA": return "hko_warn_northflood"
            case "WTMW":   return "hko_warn_tsunami"
            case "WFIRE":  return "hko_warn_fireyellow"
            case "WRAIN":  return "hko_warn_rainamber"
            default:       return "hko_warn_sms"
            }
        }
    }

    /// Loads the bundled official HKO warning PNG from `Bundle.module` for cross-platform SwiftUI rendering.
    public var swiftUIImage: Image? {
        guard let url = Bundle.module.url(forResource: iconResourceName, withExtension: "png") else {
            return nil
        }
        #if canImport(AppKit)
        if let nsImg = NSImage(contentsOf: url) {
            return Image(nsImage: nsImg)
        }
        #elseif canImport(UIKit)
        if let data = try? Data(contentsOf: url), let uiImg = UIImage(data: data) {
            return Image(uiImage: uiImg)
        }
        #endif
        return nil
    }
}

/// Real-time 1-decimal-place reading from one of HKO's 39 automatic weather stations.
public struct HKOStationReading: Identifiable, Equatable, Sendable {
    public var id: String { stationEN }
    public let stationEN: String
    public let stationTC: String
    public let temperatureC: Double
    public let coordinate: CLLocationCoordinate2D?

    public var localizedStationName: String {
        LocalizationHelper.isTraditionalChinese ? stationTC : stationEN
    }

    public var formattedTemperature: String {
        String(format: "%.1f°C", (temperatureC * 10.0).rounded() / 10.0)
    }
}

/// Live weather snapshot from the official Hong Kong Observatory (HKO) Open Data API & 1-minute regional CSV.
public struct HKWeatherSnapshot: Equatable, Sendable {
    public let temperatureC: Double
    public let humidityPercent: Int?
    public let maxRainfallMM: Double
    public let iconCode: Int
    public let activeWarnings: [HKOWarningSignal]
    public let regionalReadings: [HKOStationReading]
    public let updatedAt: Date

    /// Formatted HKO temperature rounded strictly to 1 decimal place (e.g. `"11.1°C"`).
    public var formattedTemperature: String {
        String(format: "%.1f°C", (temperatureC * 10.0).rounded() / 10.0)
    }

    /// Finds the nearest HKO automatic weather station reading to `location` (if available).
    public func nearestStationReading(to location: CLLocation?) -> HKOStationReading? {
        guard let location else { return nil }
        return regionalReadings
            .filter { $0.coordinate != nil }
            .min { lhs, rhs in
                let lLoc = CLLocation(latitude: lhs.coordinate!.latitude, longitude: lhs.coordinate!.longitude)
                let rLoc = CLLocation(latitude: rhs.coordinate!.latitude, longitude: rhs.coordinate!.longitude)
                return location.distance(from: lLoc) < location.distance(from: rLoc)
            }
    }

    /// Active warnings in the current app language.
    public var localizedWarnings: [String] {
        activeWarnings.map(\.localizedName)
    }

    /// True when rain, thunderstorms, rainstorm/typhoon signals, or extreme temperatures make sheltered transit preferable.
    public var shouldRecommendShelteredRouting: Bool {
        if maxRainfallMM >= 0.5 { return true }
        if (62...65).contains(iconCode) { return true }
        if temperatureC >= 31.5 || temperatureC <= 12.0 { return true }
        let codes = Set(activeWarnings.map { $0.id.uppercased() })
        let triggerCodes: Set<String> = [
            "WRAINA", "WRAINR", "WRAINB", "WTS", "TC1", "TC3",
            "TC8NE", "TC8NW", "TC8SE", "TC8SW", "TC9", "TC10", "WFNTSA", "WL"
        ]
        return !codes.isDisjoint(with: triggerCodes)
    }

    /// Maps official HKO weather condition icon codes (`50–93`) to crisp SF Symbols.
    public var symbolName: String {
        switch iconCode {
        case 50: return "sun.max.fill"
        case 51, 52: return "cloud.sun.fill"
        case 53, 54: return "cloud.sun.rain.fill"
        case 60, 61: return "cloud.fill"
        case 62: return "cloud.drizzle.fill"
        case 63, 64: return "cloud.heavyrain.fill"
        case 65: return "cloud.bolt.rain.fill"
        case 70...77: return "moon.stars.fill"
        case 80: return "wind"
        case 81, 82: return "humidity.fill"
        case 83, 84, 85: return "cloud.fog.fill"
        case 90, 91: return "thermometer.sun.fill"
        case 92, 93: return "thermometer.snowflake"
        default: return "cloud.sun.fill"
        }
    }

    public var symbolColor: Color {
        switch iconCode {
        case 50, 90, 91: return .orange
        case 51, 52: return .yellow
        case 53, 54, 62, 63, 64: return .cyan
        case 65: return .purple
        case 92, 93: return .teal
        default: return .secondary
        }
    }

    public var compactSummary: String {
        var parts = [formattedTemperature]
        if let hum = humidityPercent {
            parts.append("\(hum)%")
        }
        if maxRainfallMM > 0 {
            parts.append(String(format: "%.1fmm", maxRainfallMM))
        }
        return parts.joined(separator: " • ")
    }

    public static func == (lhs: HKWeatherSnapshot, rhs: HKWeatherSnapshot) -> Bool {
        lhs.formattedTemperature == rhs.formattedTemperature
            && lhs.humidityPercent == rhs.humidityPercent
            && lhs.iconCode == rhs.iconCode
            && lhs.activeWarnings == rhs.activeWarnings
    }
}

extension CLLocationCoordinate2D: @retroactive Equatable {
    public static func == (lhs: CLLocationCoordinate2D, rhs: CLLocationCoordinate2D) -> Bool {
        abs(lhs.latitude - rhs.latitude) < 1e-7 && abs(lhs.longitude - rhs.longitude) < 1e-7
    }
}

/// Polls Hong Kong Observatory (`data.weather.gov.hk`) every 60 seconds for 1 d.p. real-time temperature,
/// humidity, rainfall, and official HKO warning signals with bundled official icons.
@MainActor
public final class WeatherService: ObservableObject {
    public static let shared = WeatherService()

    @Published public private(set) var snapshot: HKWeatherSnapshot?
    @Published public private(set) var isLoading: Bool = false

    private let session: URLSession
    private var pollingTask: Task<Void, Never>?

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func startMonitoring() {
        guard pollingTask == nil else { return }
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refresh()
                try? await Task.sleep(nanoseconds: 60_000_000_000) // Refresh every 60s for live 1-min HKO feed
            }
        }
    }

    public func refresh() async {
        isLoading = true
        defer { isLoading = false }

        async let rhrReq = fetchJSON(
            "https://data.weather.gov.hk/weatherAPI/opendata/weather.php?dataType=rhrread&lang=en",
            as: HKORhrReadDTO.self
        )
        async let warnENReq = fetchJSON(
            "https://data.weather.gov.hk/weatherAPI/opendata/weather.php?dataType=warnsum&lang=en",
            as: [String: HKOWarningSummaryDTO].self
        )
        async let warnTCReq = fetchJSON(
            "https://data.weather.gov.hk/weatherAPI/opendata/weather.php?dataType=warnsum&lang=tc",
            as: [String: HKOWarningSummaryDTO].self
        )
        async let temp1MinENReq = fetchText("https://data.weather.gov.hk/weatherAPI/hko_data/regional-weather/latest_1min_temperature.csv")
        async let temp1MinTCReq = fetchText("https://data.weather.gov.hk/weatherAPI/hko_data/regional-weather/latest_1min_temperature_uc.csv")

        let (rhr, warnENDict, warnTCDict, csvEN, csvTC) = await (rhrReq, warnENReq, warnTCReq, temp1MinENReq, temp1MinTCReq)

        let regionalReadings = Self.parseOneMinTemperatures(csvEN: csvEN, csvTC: csvTC)
        let hko1MinTemp = regionalReadings.first(where: {
            $0.stationEN.caseInsensitiveCompare("HK Observatory") == .orderedSame
                || $0.stationEN.caseInsensitiveCompare("Hong Kong Observatory") == .orderedSame
        })?.temperatureC

        let fallbackIntTemp = (rhr?.temperature?.data ?? [])
            .first(where: { $0.place == "Hong Kong Observatory" })?.value
            ?? rhr?.temperature?.data?.first?.value

        guard let resolvedTemp = hko1MinTemp ?? fallbackIntTemp.map(Double.init) else {
            return
        }

        let rounded1DP = (resolvedTemp * 10.0).rounded() / 10.0
        let humidity = rhr?.humidity?.data?.first?.value
        let maxRain = (rhr?.rainfall?.data ?? []).compactMap(\.max).max() ?? 0
        let icon = rhr?.icon?.first ?? 51
        // Preserve previous active warnings if `warnsum` transiently fails (`nil`) — only clear on valid `{}` response!
        let activeWarnings: [HKOWarningSignal]
        if let warnENDict {
            activeWarnings = Self.buildActiveWarnings(enDict: warnENDict, tcDict: warnTCDict)
        } else {
            activeWarnings = snapshot?.activeWarnings ?? []
        }

        snapshot = HKWeatherSnapshot(
            temperatureC: rounded1DP,
            humidityPercent: humidity,
            maxRainfallMM: maxRain,
            iconCode: icon,
            activeWarnings: activeWarnings,
            regionalReadings: regionalReadings.isEmpty ? (snapshot?.regionalReadings ?? []) : regionalReadings,
            updatedAt: Date()
        )
    }

    private nonisolated static func buildActiveWarnings(
        enDict: [String: HKOWarningSummaryDTO]?,
        tcDict: [String: HKOWarningSummaryDTO]?
    ) -> [HKOWarningSignal] {
        guard let enDict, !enDict.isEmpty else { return [] }
        // Canonical priority order matching HKO warning details page
        let priorityOrder = [
            "WTCSGNL", "WRAIN", "WTS", "WFNTSA", "WL",
            "WMSGNL", "WCOLD", "WHOT", "WFROST", "WFIRE", "WTMW"
        ]
        let sortedKeys = enDict.keys.sorted { lhs, rhs in
            let li = priorityOrder.firstIndex(of: lhs) ?? 99
            let ri = priorityOrder.firstIndex(of: rhs) ?? 99
            if li != ri { return li < ri }
            return lhs < rhs
        }

        return sortedKeys.compactMap { key -> HKOWarningSignal? in
            guard let enItem = enDict[key], enItem.actionCode != "CANCEL" else { return nil }
            let tcItem = tcDict?[key]
            let code = (enItem.code ?? key).uppercased()

            let enName: String
            if let type = enItem.type, !type.isEmpty, let name = enItem.name, !name.lowercased().contains(type.lowercased()) {
                enName = "\(type) \(name)"
            } else {
                enName = enItem.name ?? code
            }

            let tcName: String
            if let tType = tcItem?.type, !tType.isEmpty, let tName = tcItem?.name, !tName.contains(tType) {
                tcName = "\(tType)\(tName)"
            } else {
                tcName = tcItem?.name ?? enName
            }

            return HKOWarningSignal(
                id: code,
                nameEN: enName,
                nameTC: tcName,
                iconResourceName: HKOWarningSignal.iconResource(forCode: code, statementKey: key)
            )
        }
    }

    private nonisolated static func parseOneMinTemperatures(csvEN: String?, csvTC: String?) -> [HKOStationReading] {
        guard let csvEN else { return [] }
        let enLines = csvEN.split(whereSeparator: \.isNewline).dropFirst()
        let tcLines = (csvTC ?? "").split(whereSeparator: \.isNewline).dropFirst()

        var tcByIndex: [Int: String] = [:]
        for (idx, line) in tcLines.enumerated() {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            if cols.count >= 2 {
                tcByIndex[idx] = String(cols[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        var readings: [HKOStationReading] = []
        for (idx, line) in enLines.enumerated() {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }
            let stationEN = String(cols[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rawTemp = String(cols[2]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let tempVal = Double(rawTemp) else { continue }
            let rounded = (tempVal * 10.0).rounded() / 10.0
            let stationTC = tcByIndex[idx] ?? stationCoords[stationEN]?.tc ?? stationEN
            let coord = stationCoords[stationEN].map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
            readings.append(
                HKOStationReading(
                    stationEN: stationEN,
                    stationTC: stationTC,
                    temperatureC: rounded,
                    coordinate: coord
                )
            )
        }
        return readings
    }

    /// Coordinates of key HKO Automatic Weather Stations for local district temperature matching.
    private nonisolated static let stationCoords: [String: (tc: String, lat: Double, lon: Double)] = [
        "HK Observatory": ("天文台", 22.3019, 114.1742),
        "King's Park": ("京士柏", 22.3119, 114.1728),
        "Kai Tak Runway Park": ("啟德跑道公園", 22.3050, 114.2139),
        "Kowloon City": ("九龍城", 22.3350, 114.1847),
        "Kwun Tong": ("觀塘", 22.3186, 114.2247),
        "Wong Tai Sin": ("黃大仙", 22.3394, 114.1972),
        "Sham Shui Po": ("深水埗", 22.3358, 114.1369),
        "HK Park": ("香港公園", 22.2783, 114.1622),
        "Happy Valley": ("跑馬地", 22.2706, 114.1836),
        "Shau Kei Wan": ("筲箕灣", 22.2817, 114.2361),
        "Wong Chuk Hang": ("黃竹坑", 22.2478, 114.1736),
        "Stanley": ("赤柱", 22.2142, 114.2186),
        "The Peak": ("山頂", 22.2642, 114.1550),
        "Sha Tin": ("沙田", 22.4025, 114.2100),
        "Tai Po": ("大埔", 22.4461, 114.1789),
        "Tseung Kwan O": ("將軍澳", 22.3158, 114.2556),
        "Sai Kung": ("西貢", 22.3756, 114.2744),
        "Clear Water Bay": ("清水灣", 22.2911, 114.3008),
        "Sheung Shui": ("上水", 22.5019, 114.1111),
        "Tuen Mun": ("屯門", 22.3858, 113.9642),
        "Yuen Long Park": ("元朗公園", 22.4408, 114.0183),
        "Tsuen Wan Ho Koon": ("荃灣可觀", 22.3836, 114.1078),
        "Ta Kwu Ling": ("打鼓嶺", 22.5286, 114.1567),
        "Lau Fau Shan": ("流浮山", 22.4689, 113.9836),
        "Tai Mei Tuk": ("大美督", 22.4753, 114.2375),
        "Shek Kong": ("石崗", 22.4361, 114.0847),
        "Kau Sai Chau": ("滘西洲", 22.3694, 114.3106),
        "Waglan Island": ("橫瀾島", 22.1822, 114.3033),
        "Wetland Park": ("濕地公園", 22.4667, 114.0089),
        "Tsing Yi": ("青衣", 22.3442, 114.1100),
        "Tsuen Wan Shing Mun Valley": ("荃灣城門谷", 22.3756, 114.1289),
        "Chek Lap Kok": ("赤鱲角", 22.3094, 113.9219),
        "Cheung Chau": ("長洲", 22.2011, 114.0267),
        "Peng Chau": ("坪洲", 22.2911, 114.0433)
    ]

    private nonisolated func fetchJSON<T: Decodable>(_ urlString: String, as type: T.Type) async -> T? {
        guard let url = URL(string: urlString),
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private nonisolated func fetchText(_ urlString: String) async -> String? {
        guard let url = URL(string: urlString),
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - HKO DTOs

private struct HKORhrReadDTO: Decodable, Sendable {
    let icon: [Int]?
    let temperature: HKOTemperatureWrapper?
    let humidity: HKOHumidityWrapper?
    let rainfall: HKORainfallWrapper?
}

private struct HKOTemperatureWrapper: Decodable, Sendable {
    let data: [HKOPlaceIntValue]?
}

private struct HKOHumidityWrapper: Decodable, Sendable {
    let data: [HKOPlaceIntValue]?
}

private struct HKOPlaceIntValue: Decodable, Sendable {
    let place: String?
    let value: Int?
}

private struct HKORainfallWrapper: Decodable, Sendable {
    let data: [HKORainfallItem]?
}

private struct HKORainfallItem: Decodable, Sendable {
    let place: String?
    let max: Double?
}

private struct HKOWarningSummaryDTO: Decodable, Sendable {
    let name: String?
    let code: String?
    let type: String?
    let actionCode: String?
}
