import Foundation

/// Static directory of major Hong Kong ferry piers & routes covering:
/// - **Star Ferry (`天星小輪`)** — timetable headway estimates
/// - **HKKF (`港九小輪`)** — live ETA API via `hkkfeta.com/opendata/eta/{routeId}/{direction}`
/// - **Sun Ferry (`新渡輪`)** — timetable headway estimates
public enum FerryDirectory {
    public enum FerryOperatorKind: String, Codable, Sendable {
        case starFerry
        case hkkf
        case sunFerry
    }

    public struct PierMeta: Sendable {
        public let id: String
        public let nameEN: String
        public let nameTC: String
        public let latitude: Double
        public let longitude: Double
        public let operatorKind: FerryOperatorKind
    }

    public struct FerryRouteSpec: Sendable {
        public let routeCode: String
        public let nameEN: String
        public let nameTC: String
        public let fromPierId: String
        public let toPierId: String
        public let operatorKind: FerryOperatorKind
        public let fareHKD: Double
        public let headwayMinutes: Int
        public let rideMinutes: Int
        public let firstTime: String
        public let lastTime: String
        public let hkkfRouteId: Int?
    }

    public static let piers: [PierMeta] = [
        // Star Ferry
        PierMeta(id: "SF_CEN", nameEN: "Central Ferry Pier 7 (Star Ferry)", nameTC: "中環七號碼頭 (天星小輪)", latitude: 22.2870, longitude: 114.1610, operatorKind: .starFerry),
        PierMeta(id: "SF_TST", nameEN: "Tsim Sha Tsui Star Ferry Pier", nameTC: "尖沙咀天星碼頭", latitude: 22.2938, longitude: 114.1686, operatorKind: .starFerry),
        PierMeta(id: "SF_WAC", nameEN: "Wan Chai Ferry Pier", nameTC: "灣仔渡輪碼頭", latitude: 22.2833, longitude: 114.1753, operatorKind: .starFerry),

        // HKKF (Live ETA!)
        PierMeta(id: "HKKF_CEN4", nameEN: "Central Ferry Pier 4 (Lamma)", nameTC: "中環四號碼頭 (南丫島)", latitude: 22.2869, longitude: 114.1592, operatorKind: .hkkf),
        PierMeta(id: "HKKF_CEN6", nameEN: "Central Ferry Pier 6 (Peng Chau)", nameTC: "中環六號碼頭 (坪洲)", latitude: 22.2871, longitude: 114.1604, operatorKind: .hkkf),
        PierMeta(id: "HKKF_YSW", nameEN: "Yung Shue Wan Ferry Pier", nameTC: "榕樹灣碼頭", latitude: 22.2269, longitude: 114.1095, operatorKind: .hkkf),
        PierMeta(id: "HKKF_SKW", nameEN: "Sok Kwu Wan Ferry Pier", nameTC: "索罟灣碼頭", latitude: 22.2039, longitude: 114.1304, operatorKind: .hkkf),
        PierMeta(id: "HKKF_PC", nameEN: "Peng Chau Ferry Pier", nameTC: "坪洲碼頭", latitude: 22.2845, longitude: 114.0398, operatorKind: .hkkf),

        // Sun Ferry
        PierMeta(id: "SUN_CEN5", nameEN: "Central Ferry Pier 5 (Cheung Chau)", nameTC: "中環五號碼頭 (長洲)", latitude: 22.2871, longitude: 114.1598, operatorKind: .sunFerry),
        PierMeta(id: "SUN_CEN6_MW", nameEN: "Central Ferry Pier 6 (Mui Wo)", nameTC: "中環六號碼頭 (梅窩)", latitude: 22.2872, longitude: 114.1607, operatorKind: .sunFerry),
        PierMeta(id: "SUN_CC", nameEN: "Cheung Chau Ferry Pier", nameTC: "長洲碼頭", latitude: 22.2087, longitude: 114.0277, operatorKind: .sunFerry),
        PierMeta(id: "SUN_MW", nameEN: "Mui Wo Ferry Pier", nameTC: "梅窩碼頭", latitude: 22.2647, longitude: 114.0016, operatorKind: .sunFerry),
        PierMeta(id: "SUN_NP", nameEN: "North Point Ferry Pier", nameTC: "北角渡輪碼頭", latitude: 22.2932, longitude: 114.2000, operatorKind: .sunFerry),
        PierMeta(id: "SUN_HH", nameEN: "Hung Hom Ferry Pier", nameTC: "紅磡渡輪碼頭", latitude: 22.3016, longitude: 114.1872, operatorKind: .sunFerry),
        PierMeta(id: "SUN_KC", nameEN: "Kowloon City Ferry Pier", nameTC: "九龍城渡輪碼頭", latitude: 22.3177, longitude: 114.1950, operatorKind: .sunFerry)
    ]

    public static let byId: [String: PierMeta] = Dictionary(
        uniqueKeysWithValues: piers.map { ($0.id, $0) }
    )

    public static let routeSpecs: [FerryRouteSpec] = [
        // Star Ferry
        FerryRouteSpec(routeCode: "SF1", nameEN: "Star Ferry (Central ↔ TST)", nameTC: "天星小輪 (中環 ↔ 尖沙咀)", fromPierId: "SF_CEN", toPierId: "SF_TST", operatorKind: .starFerry, fareHKD: 5.0, headwayMinutes: 8, rideMinutes: 9, firstTime: "06:30", lastTime: "23:30", hkkfRouteId: nil),
        FerryRouteSpec(routeCode: "SF2", nameEN: "Star Ferry (Wan Chai ↔ TST)", nameTC: "天星小輪 (灣仔 ↔ 尖沙咀)", fromPierId: "SF_WAC", toPierId: "SF_TST", operatorKind: .starFerry, fareHKD: 5.0, headwayMinutes: 12, rideMinutes: 10, firstTime: "07:20", lastTime: "23:00", hkkfRouteId: nil),

        // HKKF (Live ETA API)
        FerryRouteSpec(routeCode: "HKKF1", nameEN: "Central ↔ Sok Kwu Wan", nameTC: "中環 ↔ 索罟灣", fromPierId: "HKKF_CEN4", toPierId: "HKKF_SKW", operatorKind: .hkkf, fareHKD: 27.5, headwayMinutes: 60, rideMinutes: 35, firstTime: "06:45", lastTime: "23:30", hkkfRouteId: 1),
        FerryRouteSpec(routeCode: "HKKF2", nameEN: "Central ↔ Yung Shue Wan", nameTC: "中環 ↔ 榕樹灣", fromPierId: "HKKF_CEN4", toPierId: "HKKF_YSW", operatorKind: .hkkf, fareHKD: 22.1, headwayMinutes: 30, rideMinutes: 27, firstTime: "06:00", lastTime: "00:30", hkkfRouteId: 2),
        FerryRouteSpec(routeCode: "HKKF3", nameEN: "Central ↔ Peng Chau", nameTC: "中環 ↔ 坪洲", fromPierId: "HKKF_CEN6", toPierId: "HKKF_PC", operatorKind: .hkkf, fareHKD: 19.8, headwayMinutes: 45, rideMinutes: 30, firstTime: "06:20", lastTime: "00:30", hkkfRouteId: 3),

        // Sun Ferry
        FerryRouteSpec(routeCode: "SUN1", nameEN: "Central ↔ Cheung Chau", nameTC: "中環 ↔ 長洲", fromPierId: "SUN_CEN5", toPierId: "SUN_CC", operatorKind: .sunFerry, fareHKD: 14.8, headwayMinutes: 30, rideMinutes: 40, firstTime: "06:00", lastTime: "00:15", hkkfRouteId: nil),
        FerryRouteSpec(routeCode: "SUN2", nameEN: "Central ↔ Mui Wo", nameTC: "中環 ↔ 梅窩", fromPierId: "SUN_CEN6_MW", toPierId: "SUN_MW", operatorKind: .sunFerry, fareHKD: 17.2, headwayMinutes: 40, rideMinutes: 40, firstTime: "06:10", lastTime: "00:30", hkkfRouteId: nil),
        FerryRouteSpec(routeCode: "SUN3", nameEN: "North Point ↔ Hung Hom", nameTC: "北角 ↔ 紅磡", fromPierId: "SUN_NP", toPierId: "SUN_HH", operatorKind: .sunFerry, fareHKD: 9.0, headwayMinutes: 30, rideMinutes: 8, firstTime: "07:05", lastTime: "19:35", hkkfRouteId: nil),
        FerryRouteSpec(routeCode: "SUN4", nameEN: "North Point ↔ Kowloon City", nameTC: "北角 ↔ 九龍城", fromPierId: "SUN_NP", toPierId: "SUN_KC", operatorKind: .sunFerry, fareHKD: 9.0, headwayMinutes: 30, rideMinutes: 14, firstTime: "07:05", lastTime: "19:35", hkkfRouteId: nil)
    ]

    public static var busStops: [BusStop] {
        piers.map {
            BusStop(
                stopId: $0.id,
                busOperator: .ferry,
                nameEN: $0.nameEN,
                nameTC: $0.nameTC,
                latitude: $0.latitude,
                longitude: $0.longitude
            )
        }
    }

    public static var routes: [BusRoute] {
        var result: [BusRoute] = []
        for spec in routeSpecs {
            guard let from = byId[spec.fromPierId], let to = byId[spec.toPierId] else { continue }
            result.append(
                BusRoute(
                    id: "FERRY:\(spec.routeCode):O",
                    busOperator: .ferry,
                    routeCode: spec.routeCode,
                    direction: "O",
                    originEN: from.nameEN,
                    originTC: from.nameTC,
                    destEN: to.nameEN,
                    destTC: to.nameTC,
                    firstBusTime: spec.firstTime,
                    lastBusTime: spec.lastTime,
                    fullFareHKD: spec.fareHKD
                )
            )
            result.append(
                BusRoute(
                    id: "FERRY:\(spec.routeCode):I",
                    busOperator: .ferry,
                    routeCode: spec.routeCode,
                    direction: "I",
                    originEN: to.nameEN,
                    originTC: to.nameTC,
                    destEN: from.nameEN,
                    destTC: from.nameTC,
                    firstBusTime: spec.firstTime,
                    lastBusTime: spec.lastTime,
                    fullFareHKD: spec.fareHKD
                )
            )
        }
        return result
    }

    public static var routeStopsGraph: [String: [String]] {
        var graph: [String: [String]] = [:]
        for spec in routeSpecs {
            graph["FERRY:\(spec.routeCode):O"] = ["FERRY:\(spec.fromPierId)", "FERRY:\(spec.toPierId)"]
            graph["FERRY:\(spec.routeCode):I"] = ["FERRY:\(spec.toPierId)", "FERRY:\(spec.fromPierId)"]
        }
        return graph
    }

    /// Returns live-queryable HKKF routes served by `pierId` along with API direction (`"outbound"` or `"inbound"`).
    public static func hkkfQueries(forPierId pierId: String) -> [(spec: FerryRouteSpec, apiDirection: String, destEN: String, destTC: String)] {
        var queries: [(FerryRouteSpec, String, String, String)] = []
        for spec in routeSpecs where spec.operatorKind == .hkkf && spec.hkkfRouteId != nil {
            if spec.fromPierId == pierId, let dest = byId[spec.toPierId] {
                queries.append((spec, "outbound", dest.nameEN, dest.nameTC))
            } else if spec.toPierId == pierId, let dest = byId[spec.fromPierId] {
                queries.append((spec, "inbound", dest.nameEN, dest.nameTC))
            }
        }
        return queries
    }

    /// Generates official headway timetable ETAs for Star Ferry and Sun Ferry piers (or as fallback for HKKF).
    public static func scheduledETAs(forPierId pierId: String, includeHKKFFallback: Bool = false, referenceDate: Date = Date()) -> [BusETA] {
        var hkCal = Calendar(identifier: .gregorian)
        hkCal.timeZone = TimeZone(identifier: "Asia/Hong_Kong") ?? .current
        let comps = hkCal.dateComponents([.hour, .minute], from: referenceDate)
        let nowMins = (comps.hour ?? 12) * 60 + (comps.minute ?? 0)

        var items: [BusETA] = []
        for spec in routeSpecs {
            if spec.operatorKind == .hkkf && !includeHKKFFallback { continue }

            let isOutbound = (spec.fromPierId == pierId)
            let isInbound = (spec.toPierId == pierId)
            guard isOutbound || isInbound else { continue }
            guard let dest = byId[isOutbound ? spec.toPierId : spec.fromPierId] else { continue }

            let startMins = parseHHMM(spec.firstTime)
            let rawEnd = parseHHMM(spec.lastTime)
            let endMins = rawEnd < startMins ? rawEnd + 1440 : rawEnd
            let adjNow = nowMins < startMins && rawEnd < startMins ? nowMins + 1440 : nowMins
            if adjNow < startMins - 15 || adjNow > endMins { continue }

            let cycle = max(1, spec.headwayMinutes)
            // Anchor sailing headway deterministically to first sailing `startMins` instead of midnight modulo
            let elapsed = max(0, adjNow - startMins)
            let mod = elapsed % cycle
            let firstWait = adjNow < startMins ? (startMins - adjNow) : (mod == 0 ? 1 : (cycle - mod))

            let remarkEN: String
            let remarkTC: String
            switch spec.operatorKind {
            case .starFerry:
                remarkEN = "Star Ferry • Estimated headway"
                remarkTC = "天星小輪 • 預計班距"
            case .sunFerry:
                remarkEN = "Sun Ferry • Estimated headway"
                remarkTC = "新渡輪 • 預計班距"
            case .hkkf:
                remarkEN = "HKKF • Estimated schedule"
                remarkTC = "港九小輪 • 預計時間表"
            }

            let dirCode = isOutbound ? "O" : "I"
            for seq in 0..<2 {
                let offsetMins = firstWait + seq * cycle
                if adjNow + offsetMins > endMins { break }
                let etaDate = referenceDate.addingTimeInterval(TimeInterval(offsetMins * 60))
                items.append(
                    BusETA(
                        id: "FERRY:\(pierId):\(spec.routeCode):\(dirCode):\(seq + 1):\(offsetMins)",
                        busOperator: .ferry,
                        route: spec.routeCode,
                        direction: dirCode,
                        destinationEN: dest.nameEN,
                        destinationTC: dest.nameTC,
                        etaDate: etaDate,
                        remarksEN: remarkEN,
                        remarksTC: remarkTC,
                        etaSequence: seq + 1,
                        isEstimated: true
                    )
                )
            }
        }
        return items.sorted { ($0.etaDate ?? .distantFuture) < ($1.etaDate ?? .distantFuture) }
    }

    private static func parseHHMM(_ raw: String) -> Int {
        let parts = raw.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return 0 }
        return parts[0] * 60 + parts[1]
    }
}
