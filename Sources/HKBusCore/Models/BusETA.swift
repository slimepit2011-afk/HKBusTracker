import Foundation

/// Unified live ETA entry for a bus arrival at a stop.
public struct BusETA: Identifiable, Hashable, Sendable {
    public let id: String
    public let busOperator: BusOperator
    public let route: String
    public let direction: String
    public let destinationEN: String
    public let destinationTC: String
    public let etaDate: Date?
    public let remarksEN: String
    public let remarksTC: String
    public let etaSequence: Int
    public let isEstimated: Bool

    public init(
        id: String,
        busOperator: BusOperator,
        route: String,
        direction: String,
        destinationEN: String,
        destinationTC: String,
        etaDate: Date?,
        remarksEN: String,
        remarksTC: String,
        etaSequence: Int,
        isEstimated: Bool = false
    ) {
        self.id = id
        self.busOperator = busOperator
        self.route = route
        self.direction = direction
        self.destinationEN = destinationEN
        self.destinationTC = destinationTC
        self.etaDate = etaDate
        self.remarksEN = remarksEN
        self.remarksTC = remarksTC
        self.etaSequence = etaSequence
        self.isEstimated = isEstimated
    }

    /// Localized destination name (falls back to English).
    public var localizedDestination: String {
        if LocalizationHelper.isTraditionalChinese, !destinationTC.trimmingCharacters(in: .whitespaces).isEmpty {
            return destinationTC
        }
        return destinationEN.isEmpty ? destinationTC : destinationEN
    }

    /// Localized remarks (e.g., "Scheduled Bus" / "原定班次").
    public var localizedRemarks: String {
        if LocalizationHelper.isTraditionalChinese, !remarksTC.trimmingCharacters(in: .whitespaces).isEmpty {
            return remarksTC
        }
        return remarksEN.isEmpty ? remarksTC : remarksEN
    }

    /// Computes whole minutes remaining relative to `referenceDate` (defaults to now).
    public func minutesRemaining(from referenceDate: Date = Date()) -> Int? {
        guard let etaDate else { return nil }
        let seconds = etaDate.timeIntervalSince(referenceDate)
        return max(0, Int(floor(seconds / 60.0)))
    }

    /// Human-readable countdown badge text (e.g. `"Arriving"`, `"3 min"`, `"~4 min"`, `"即將到達"`, `"3 分鐘"`, `"約 4 分鐘"`).
    public func formattedCountdown(from referenceDate: Date = Date()) -> String {
        guard let minutes = minutesRemaining(from: referenceDate) else {
            return LocalizationHelper.text(en: "No ETA", tc: "暫無班次")
        }
        if minutes <= 0 {
            if isEstimated {
                return LocalizationHelper.text(en: "~Arriving", tc: "約即將到達")
            }
            return LocalizationHelper.text(en: "Arriving", tc: "即將到達")
        }
        if isEstimated {
            return LocalizationHelper.text(en: "~\(minutes) min", tc: "約 \(minutes) 分鐘")
        }
        return LocalizationHelper.text(en: "\(minutes) min", tc: "\(minutes) 分鐘")
    }
}

// MARK: - ISO-8601 Date Parsing

public enum ETADateParser {
    private static let formatterWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let formatterStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let formatterMTR: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Hong_Kong")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    public static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return formatterStandard.date(from: raw) ?? formatterWithFractional.date(from: raw)
    }

    public static func parseMTR(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return formatterMTR.date(from: raw)
    }
}

// MARK: - KMB ETA DTOs

public struct KMBETAResponse: Codable, Sendable {
    public let data: [KMBETADTO]
}

public struct KMBETADTO: Codable, Sendable {
    public let route: String
    public let dir: String?
    public let dest_tc: String?
    public let dest_en: String?
    public let eta_seq: Int?
    public let eta: String?
    public let rmk_tc: String?
    public let rmk_en: String?
    public let seq: Int?

    public func toBusETA(stopId: String) -> BusETA {
        let seqNum = eta_seq ?? 0
        let stopSeq = seq ?? 0
        let dirStr = dir ?? ""
        return BusETA(
            id: "KMB:\(stopId):\(route):\(dirStr):\(stopSeq):\(seqNum):\(eta ?? "")",
            busOperator: .kmb,
            route: route,
            direction: dirStr,
            destinationEN: dest_en ?? "",
            destinationTC: dest_tc ?? "",
            etaDate: ETADateParser.parse(eta),
            remarksEN: rmk_en ?? "",
            remarksTC: rmk_tc ?? "",
            etaSequence: seqNum
        )
    }
}

// MARK: - Citybus Batch Stop-ETA DTOs

public struct CitybusETAResponse: Codable, Sendable {
    public let data: [CitybusETADTO]
}

/// Matches `GET /v1/transport/batch/stop-eta/CTB/{stop_id}` (and `?lang=zh-hant`).
public struct CitybusETADTO: Codable, Sendable {
    public let route: String
    public let dir: String?
    public let seq: Int?
    public let dest: String?
    public let eta_seq: Int?
    public let eta: String?
    public let rmk: String?

    public func toBusETA(stopId: String, isTraditionalChinese: Bool) -> BusETA {
        let seqNum = eta_seq ?? 0
        let stopSeq = seq ?? 0
        let dirStr = dir ?? ""
        let destStr = dest ?? ""
        let rmkStr = rmk ?? ""
        return BusETA(
            id: "CTB:\(stopId):\(route):\(dirStr):\(stopSeq):\(seqNum):\(eta ?? "")",
            busOperator: .citybus,
            route: route,
            direction: dirStr,
            destinationEN: isTraditionalChinese ? "" : destStr,
            destinationTC: isTraditionalChinese ? destStr : "",
            etaDate: ETADateParser.parse(eta),
            remarksEN: isTraditionalChinese ? "" : rmkStr,
            remarksTC: isTraditionalChinese ? rmkStr : "",
            etaSequence: seqNum
        )
    }
}

// MARK: - Citybus Route & Route-Stop DTOs (used to discover all CTB stop IDs)

public struct CitybusRouteListResponse: Codable, Sendable {
    public let data: [CitybusRouteDTO]
}

public struct CitybusRouteDTO: Codable, Sendable {
    public let route: String
}

public struct CitybusRouteStopResponse: Codable, Sendable {
    public let data: [CitybusRouteStopDTO]
}

public struct CitybusRouteStopDTO: Codable, Sendable {
    public let stop: String
}

// MARK: - MTR Next Train DTOs

public struct MTRScheduleResponse: Codable, Sendable {
    public let status: Int?
    public let message: String?
    public let isdelay: String?
    public let data: [String: MTRStationScheduleDTO]?
}

public struct MTRStationScheduleDTO: Codable, Sendable {
    public let UP: [MTRTrainDTO]?
    public let DOWN: [MTRTrainDTO]?
}

public struct MTRTrainDTO: Codable, Sendable {
    public let seq: String?
    public let dest: String?
    public let plat: String?
    public let time: String?
    public let ttnt: String?
    public let valid: String?

    public func toBusETA(lineCode: String, stationCode: String, direction: String) -> BusETA? {
        if valid == "N" { return nil }
        let destCode = dest ?? ""
        let destEN = MTRStationDirectory.localizedStationName(destCode, isTraditionalChinese: false)
        let destTC = MTRStationDirectory.localizedStationName(destCode, isTraditionalChinese: true)
        let lineEN = MTRStationDirectory.lineNames[lineCode]?.en ?? lineCode
        let lineTC = MTRStationDirectory.lineNames[lineCode]?.tc ?? lineCode
        let platStr = plat ?? ""
        let rmkEN = platStr.isEmpty ? lineEN : "\(lineEN) • Platform \(platStr)"
        let rmkTC = platStr.isEmpty ? lineTC : "\(lineTC) • \(platStr)號月台"
        let seqInt = Int(seq ?? "") ?? 0

        return BusETA(
            id: "MTR:\(stationCode):\(lineCode):\(direction):\(seqInt):\(time ?? "")",
            busOperator: .mtr,
            route: lineCode,
            direction: direction,
            destinationEN: destEN,
            destinationTC: destTC,
            etaDate: ETADateParser.parseMTR(time),
            remarksEN: rmkEN,
            remarksTC: rmkTC,
            etaSequence: seqInt
        )
    }
}

// MARK: - MTR Light Rail (輕鐵 / LRT) Next Train DTOs

public struct LRTScheduleResponse: Codable, Sendable {
    public let status: Int?
    public let system_time: String?
    public let platform_list: [LRTPlatformDTO]?
}

public struct LRTPlatformDTO: Codable, Sendable {
    public let platform_id: Int?
    public let route_list: [LRTTrainDTO]?
}

public struct LRTTrainDTO: Codable, Sendable {
    public let route_no: String?
    public let dest_en: String?
    public let dest_ch: String?
    public let time_en: String?
    public let time_ch: String?
    public let train_length: Int?
    public let arrival_departure: String?
    public let stop: Int?

    public func toBusETA(stationId: String, platformId: Int, sequence: Int, referenceNow: Date = Date()) -> BusETA? {
        guard let routeNo = route_no, !routeNo.isEmpty else { return nil }
        if stop == 1 { return nil } // Stopped / out of service marker

        let parsedDate = Self.parseRelativeTime(time_en, now: referenceNow)
        let cars = train_length ?? 1
        let carEN = cars >= 2 ? "2-car" : "1-car"
        let carTC = cars >= 2 ? "雙卡" : "單卡"
        let rmkEN = "Platform \(platformId) • \(carEN)"
        let rmkTC = "\(platformId)號月台 • \(carTC)"

        return BusETA(
            id: "LRT:\(stationId):P\(platformId):\(routeNo):\(dest_en ?? ""):\(sequence):\(time_en ?? "")",
            busOperator: .lrt,
            route: routeNo,
            direction: "P\(platformId)",
            destinationEN: dest_en ?? "",
            destinationTC: dest_ch ?? "",
            etaDate: parsedDate,
            remarksEN: rmkEN,
            remarksTC: rmkTC,
            etaSequence: sequence
        )
    }

    private static func parseRelativeTime(_ raw: String?, now: Date) -> Date? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !text.isEmpty else {
            return nil
        }
        if text == "-" || text.contains("arriving") || text.contains("departing") {
            return now
        }
        let digits = text.prefix { $0.isNumber }
        if let mins = Int(digits) {
            return now.addingTimeInterval(TimeInterval(mins * 60))
        }
        return nil
    }
}

// MARK: - New Lantao Bus (NLB / 新大嶼山巴士) DTOs

public struct NLBRouteListResponse: Codable, Sendable {
    public let routes: [NLBRouteDTO]?
}

public struct NLBRouteDTO: Codable, Sendable {
    public let routeId: Int
    public let routeNo: String
    public let routeName_c: String?
    public let routeName_e: String?
    public let overnightRoute: Int?
    public let specialRoute: Int?

    public func toBusRoute() -> BusRoute {
        let enParts = (routeName_e ?? "").split(separator: ">").map { $0.trimmingCharacters(in: .whitespaces) }
        let tcParts = (routeName_c ?? "").split(separator: ">").map { $0.trimmingCharacters(in: .whitespaces) }
        return BusRoute(
            id: "NLB:\(routeId)",
            busOperator: .nlb,
            routeCode: routeNo,
            direction: String(routeId),
            serviceType: "1",
            originEN: enParts.first ?? "",
            originTC: tcParts.first ?? "",
            destEN: enParts.count > 1 ? enParts[1] : (enParts.first ?? ""),
            destTC: tcParts.count > 1 ? tcParts[1] : (tcParts.first ?? "")
        )
    }
}

public struct NLBStopListResponse: Codable, Sendable {
    public let stops: [NLBStopDTO]?
}

public struct NLBStopDTO: Codable, Sendable {
    public let stopId: Int
    public let stopName_c: String?
    public let stopName_e: String?
    public let latitude: String?
    public let longitude: String?
    public let fare: String?
    public let fareHoliday: String?

    public func toBusStop() -> BusStop? {
        guard let latStr = latitude, let lonStr = longitude,
              let lat = Double(latStr), let lon = Double(lonStr),
              (-90...90).contains(lat), (-180...180).contains(lon) else {
            return nil
        }
        return BusStop(
            stopId: String(stopId),
            busOperator: .nlb,
            nameEN: stopName_e ?? "NLB Stop \(stopId)",
            nameTC: stopName_c ?? stopName_e ?? "大嶼山巴士站 \(stopId)",
            latitude: lat,
            longitude: lon
        )
    }
}

public struct NLBETAResponse: Codable, Sendable {
    public let estimatedArrivals: [NLBETADTO]?
}

public struct NLBETADTO: Codable, Sendable {
    public let estimatedArrivalTime: String?
    public let routeVariantName: String?
    public let departed: Int?
    public let noGPS: Int?
    public let wheelChair: Int?

    public func toBusETA(routeNo: String, routeId: String, stopId: String, destEN: String, destTC: String, sequence: Int) -> BusETA? {
        guard let rawTime = estimatedArrivalTime, !rawTime.isEmpty else { return nil }
        let parsedDate = ETADateParser.parseMTR(rawTime)
        let isScheduled = (noGPS == 1)
        let rmkEN = [isScheduled ? "Scheduled" : "Live GPS", routeVariantName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " • ")
        let rmkTC = [isScheduled ? "原定班次" : "實時 GPS", routeVariantName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " • ")
        return BusETA(
            id: "NLB:\(stopId):\(routeId):\(sequence):\(rawTime)",
            busOperator: .nlb,
            route: routeNo,
            direction: routeId,
            destinationEN: destEN,
            destinationTC: destTC,
            etaDate: parsedDate,
            remarksEN: rmkEN,
            remarksTC: rmkTC,
            etaSequence: sequence
        )
    }
}

// MARK: - HKKF (Hong Kong & Kowloon Ferry / 港九小輪) Live ETA DTOs

public struct HKKFETAResponse: Codable, Sendable {
    public let type: String?
    public let version: String?
    public let data: [HKKFETADTO]?
}

public struct HKKFETADTO: Codable, Sendable {
    public let route_id: Int?
    public let direction: String?
    public let date: String?
    public let session_time: String?
    public let ETA: String?

    private static let hkTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Hong_Kong")
        f.dateFormat = "HH:mm"
        return f
    }()

    public var formattedArrivalHHMM: String? {
        guard let etaStr = ETA, let arrivalDate = ETADateParser.parse(etaStr) else { return nil }
        return Self.hkTimeFormatter.string(from: arrivalDate)
    }

    public func toBusETA(routeCode: String, pierId: String, destEN: String, destTC: String, sequence: Int) -> BusETA? {
        guard let etaStr = ETA, let arrivalDate = ETADateParser.parse(etaStr) else { return nil }
        let dirCode = (direction == "inbound") ? "I" : "O"
        let schedNote = session_time.map { String($0.prefix(5)) }
        let arrHHMM = Self.hkTimeFormatter.string(from: arrivalDate)

        // HKKF API's `ETA` is the estimated ARRIVAL at the destination pier for an already-departed sailing,
        // NOT the departure time from the origin pier. Keep `etaDate: nil` so it NEVER counts down as an origin departure!
        let rmkEN = schedNote.map { "En route (sailed \($0)) • Est. arr dest \(arrHHMM)" } ?? "En route • Est. arr dest \(arrHHMM)"
        let rmkTC = schedNote.map { "航行中（\($0) 開出）• 預計 \(arrHHMM) 抵達終點" } ?? "航行中 • 預計 \(arrHHMM) 抵達終點"
        return BusETA(
            id: "FERRY:\(pierId):\(routeCode):\(dirCode):\(sequence):\(etaStr)",
            busOperator: .ferry,
            route: routeCode,
            direction: dirCode,
            destinationEN: destEN,
            destinationTC: destTC,
            etaDate: nil,
            remarksEN: rmkEN,
            remarksTC: rmkTC,
            etaSequence: sequence,
            isEstimated: true
        )
    }
}
