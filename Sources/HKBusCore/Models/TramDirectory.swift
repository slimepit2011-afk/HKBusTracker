import Foundation

/// Static directory of Hong Kong Tramways (`叮叮`) stops, core routes, and deterministic headway ETA fallback.
public enum TramDirectory {
    public struct StopMeta: Sendable {
        public let code: String
        public let nameEN: String
        public let nameTC: String
        public let latitude: Double
        public let longitude: Double
        public let directions: [String] // "E", "W", "HV"
    }

    public static let adultFareHKD: Double = 3.0

    /// Key Hong Kong Island tram stops running west-to-east from Kennedy Town to Shau Kei Wan, plus Happy Valley loop.
    public static let stops: [StopMeta] = [
        StopMeta(code: "KTN", nameEN: "Kennedy Town Terminus", nameTC: "堅尼地城總站", latitude: 22.2817, longitude: 114.1286, directions: ["E", "W"]),
        StopMeta(code: "SWT", nameEN: "Smithfield", nameTC: "士美菲路", latitude: 22.2827, longitude: 114.1306, directions: ["E", "W"]),
        StopMeta(code: "NHW", nameEN: "North Street", nameTC: "北街", latitude: 22.2835, longitude: 114.1329, directions: ["E", "W"]),
        StopMeta(code: "WTP", nameEN: "Whitty Street", nameTC: "屈地街", latitude: 22.2869, longitude: 114.1355, directions: ["E", "W"]),
        StopMeta(code: "WST", nameEN: "Water Street", nameTC: "水街", latitude: 22.2877, longitude: 114.1397, directions: ["E", "W"]),
        StopMeta(code: "SYT", nameEN: "Sai Ying Pun (Centre St)", nameTC: "正街", latitude: 22.2881, longitude: 114.1434, directions: ["E", "W"]),
        StopMeta(code: "EST", nameEN: "Eastern Street", nameTC: "東邊街", latitude: 22.2881, longitude: 114.1456, directions: ["E", "W"]),
        StopMeta(code: "WSW", nameEN: "Western Market", nameTC: "西港城", latitude: 22.2869, longitude: 114.1506, directions: ["E", "W"]),
        StopMeta(code: "SHW", nameEN: "Sheung Wan (Cleverly St)", nameTC: "急庇利街", latitude: 22.2863, longitude: 114.1525, directions: ["E", "W"]),
        StopMeta(code: "JBL", nameEN: "Jubilee Street", nameTC: "租庇利街", latitude: 22.2845, longitude: 114.1552, directions: ["E", "W"]),
        StopMeta(code: "DVR", nameEN: "Des Voeux Rd Central (Pottinger St)", nameTC: "鉢典乍街", latitude: 22.2829, longitude: 114.1566, directions: ["E", "W"]),
        StopMeta(code: "PDT", nameEN: "Pedder Street", nameTC: "畢打街", latitude: 22.2818, longitude: 114.1583, directions: ["E", "W"]),
        StopMeta(code: "BKC", nameEN: "Bank Street", nameTC: "銀行街", latitude: 22.2804, longitude: 114.1604, directions: ["E", "W"]),
        StopMeta(code: "ADM", nameEN: "Admiralty MTR Station", nameTC: "金鐘港鐵站", latitude: 22.2788, longitude: 114.1649, directions: ["E", "W"]),
        StopMeta(code: "ARL", nameEN: "Arsenal Street", nameTC: "軍器廠街", latitude: 22.2781, longitude: 114.1684, directions: ["E", "W"]),
        StopMeta(code: "LUR", nameEN: "Luard Road", nameTC: "盧押道", latitude: 22.2775, longitude: 114.1715, directions: ["E", "W"]),
        StopMeta(code: "OBR", nameEN: "O'Brien Road", nameTC: "柯布連道", latitude: 22.2773, longitude: 114.1736, directions: ["E", "W"]),
        StopMeta(code: "FLR", nameEN: "Fleming Road", nameTC: "菲林明道", latitude: 22.2775, longitude: 114.1757, directions: ["E", "W"]),
        StopMeta(code: "TRR", nameEN: "Tonnochy Road", nameTC: "杜老誌道", latitude: 22.2780, longitude: 114.1782, directions: ["E", "W"]),
        StopMeta(code: "CSR", nameEN: "Canal Road West", nameTC: "堅拿道西", latitude: 22.2786, longitude: 114.1815, directions: ["E", "W", "HV"]),
        StopMeta(code: "HVR", nameEN: "Happy Valley Terminus", nameTC: "跑馬地總站", latitude: 22.2698, longitude: 114.1856, directions: ["HV"]),
        StopMeta(code: "HVB", nameEN: "Broadwood Road", nameTC: "樂活道", latitude: 22.2724, longitude: 114.1857, directions: ["HV"]),
        StopMeta(code: "HVL", nameEN: "Leighton Road", nameTC: "禮頓道", latitude: 22.2768, longitude: 114.1839, directions: ["HV"]),
        StopMeta(code: "PFS", nameEN: "Percival Street", nameTC: "波斯富街", latitude: 22.2797, longitude: 114.1835, directions: ["E", "W"]),
        StopMeta(code: "PTN", nameEN: "Paterson Street", nameTC: "百德新街", latitude: 22.2804, longitude: 114.1859, directions: ["E", "W"]),
        StopMeta(code: "VPK", nameEN: "Victoria Park", nameTC: "維多利亞公園", latitude: 22.2812, longitude: 114.1887, directions: ["E", "W"]),
        StopMeta(code: "THU", nameEN: "Tin Hau MTR Station", nameTC: "天后港鐵站", latitude: 22.2825, longitude: 114.1917, directions: ["E", "W"]),
        StopMeta(code: "FSH", nameEN: "Fortress Hill", nameTC: "炮台山", latitude: 22.2877, longitude: 114.1939, directions: ["E", "W"]),
        StopMeta(code: "NSP", nameEN: "North Point (Chun Yeung St)", nameTC: "春秧街", latitude: 22.2908, longitude: 114.1989, directions: ["E", "W"]),
        StopMeta(code: "NPT", nameEN: "North Point (Shu Kuk St)", nameTC: "書局街", latitude: 22.2912, longitude: 114.2007, directions: ["E", "W"]),
        StopMeta(code: "KQR", nameEN: "Healthy Street East", nameTC: "健康東街", latitude: 22.2904, longitude: 114.2054, directions: ["E", "W"]),
        StopMeta(code: "QBY", nameEN: "Quarry Bay (Mount Parker)", nameTC: "柏架山道", latitude: 22.2873, longitude: 114.2102, directions: ["E", "W"]),
        StopMeta(code: "TKO", nameEN: "Tai Koo (Kornhill)", nameTC: "康山", latitude: 22.2845, longitude: 114.2165, directions: ["E", "W"]),
        StopMeta(code: "SWH", nameEN: "Sai Wan Ho (Tai Hong St)", nameTC: "太康街", latitude: 22.2826, longitude: 114.2219, directions: ["E", "W"]),
        StopMeta(code: "SKR", nameEN: "Shau Kei Wan Rd (Hoi An St)", nameTC: "海晏街", latitude: 22.2804, longitude: 114.2254, directions: ["E", "W"]),
        StopMeta(code: "SKW", nameEN: "Shau Kei Wan Terminus", nameTC: "筲箕灣總站", latitude: 22.2791, longitude: 114.2286, directions: ["E", "W"])
    ]

    public static let byCode: [String: StopMeta] = Dictionary(
        uniqueKeysWithValues: stops.map { ($0.code, $0) }
    )

    public static let mainEastboundCodes: [String] = [
        "KTN", "SWT", "NHW", "WTP", "WST", "SYT", "EST", "WSW", "SHW", "JBL", "DVR", "PDT", "BKC",
        "ADM", "ARL", "LUR", "OBR", "FLR", "TRR", "CSR", "PFS", "PTN", "VPK", "THU", "FSH", "NSP",
        "NPT", "KQR", "QBY", "TKO", "SWH", "SKR", "SKW"
    ]

    public static let happyValleyCodes: [String] = [
        "CSR", "HVL", "HVB", "HVR", "HVB", "HVL", "CSR"
    ]

    public static var busStops: [BusStop] {
        stops.map {
            BusStop(
                stopId: $0.code,
                busOperator: .tram,
                nameEN: $0.nameEN,
                nameTC: $0.nameTC,
                latitude: $0.latitude,
                longitude: $0.longitude
            )
        }
    }

    public static var routes: [BusRoute] {
        [
            BusRoute(
                id: "TRAM:EB:O",
                busOperator: .tram,
                routeCode: "EB",
                direction: "O",
                originEN: "Kennedy Town",
                originTC: "堅尼地城",
                destEN: "Shau Kei Wan",
                destTC: "筲箕灣",
                firstBusTime: "05:35",
                lastBusTime: "00:05",
                fullFareHKD: adultFareHKD
            ),
            BusRoute(
                id: "TRAM:WB:I",
                busOperator: .tram,
                routeCode: "WB",
                direction: "I",
                originEN: "Shau Kei Wan",
                originTC: "筲箕灣",
                destEN: "Kennedy Town",
                destTC: "堅尼地城",
                firstBusTime: "05:30",
                lastBusTime: "00:00",
                fullFareHKD: adultFareHKD
            ),
            BusRoute(
                id: "TRAM:HV:O",
                busOperator: .tram,
                routeCode: "HV",
                direction: "O",
                originEN: "Happy Valley",
                originTC: "跑馬地",
                destEN: "Kennedy Town / Shau Kei Wan",
                destTC: "堅尼地城 / 筲箕灣",
                firstBusTime: "06:00",
                lastBusTime: "23:55",
                fullFareHKD: adultFareHKD
            )
        ]
    }

    public static var routeStopsGraph: [String: [String]] {
        [
            "TRAM:EB:O": mainEastboundCodes.map { "TRAM:\($0)" },
            "TRAM:WB:I": mainEastboundCodes.reversed().map { "TRAM:\($0)" },
            "TRAM:HV:O": happyValleyCodes.map { "TRAM:\($0)" }
        ]
    }

    /// Generates deterministic headway-based estimated tram departures (06:00–00:00 HK time, 3–6 min frequency)
    /// used as a reliable fallback when live HK Tramways feed is unreachable.
    public static func scheduledETAs(forStopId stopId: String, referenceDate: Date = Date()) -> [BusETA] {
        guard let meta = byCode[stopId] else { return [] }

        var hkCal = Calendar(identifier: .gregorian)
        hkCal.timeZone = TimeZone(identifier: "Asia/Hong_Kong") ?? .current
        let comps = hkCal.dateComponents([.hour, .minute], from: referenceDate)
        let hour = comps.hour ?? 12
        let minute = comps.minute ?? 0

        // Trams generally pause 00:15 - 05:30
        if hour >= 1 && (hour < 5 || (hour == 5 && minute < 30)) {
            return []
        }

        let isPeak = (7...9).contains(hour) || (17...20).contains(hour)
        let headwayMins = isPeak ? 4 : 6
        // Deterministic offset across launches (avoid String.hashValue which randomizes per process!)
        let stopOffset = stopId.utf8.reduce(0) { $0 + Int($1) } % headwayMins

        var items: [BusETA] = []
        let destSpecs: [(dir: String, route: String, destEN: String, destTC: String, phase: Int)] = meta.directions.compactMap { d in
            switch d {
            case "E": return ("O", "EB", "Shau Kei Wan", "筲箕灣", 0)
            case "W": return ("I", "WB", "Kennedy Town", "堅尼地城", 2)
            case "HV": return ("O", "HV", "Happy Valley", "跑馬地", 1)
            default: return nil
            }
        }

        for spec in destSpecs {
            let minutesIntoCycle = (minute + stopOffset + spec.phase) % headwayMins
            let firstWait = minutesIntoCycle == 0 ? 1 : (headwayMins - minutesIntoCycle)
            for seq in 0..<3 {
                let offsetMins = firstWait + seq * headwayMins
                let etaDate = referenceDate.addingTimeInterval(TimeInterval(offsetMins * 60))
                items.append(
                    BusETA(
                        id: "TRAM:\(stopId):\(spec.route):\(spec.dir):\(seq + 1):\(offsetMins)",
                        busOperator: .tram,
                        route: spec.route,
                        direction: spec.dir,
                        destinationEN: spec.destEN,
                        destinationTC: spec.destTC,
                        etaDate: etaDate,
                        remarksEN: "Estimated • Headway • HK$3.0",
                        remarksTC: "預計班距 • $3.0",
                        etaSequence: seq + 1,
                        isEstimated: true
                    )
                )
            }
        }
        return items.sorted { ($0.etaDate ?? .distantFuture) < ($1.etaDate ?? .distantFuture) }
    }
}
