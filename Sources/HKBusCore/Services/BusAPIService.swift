import Foundation

/// Errors surfaced by the Hong Kong Bus API layer.
public enum BusAPIError: LocalizedError, Sendable {
    case invalidURL
    case httpError(statusCode: Int)
    case decodingFailed(String)
    case networkUnavailable(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return LocalizationHelper.text(en: "Invalid API URL.", tc: "無效的 API 網址。")
        case .httpError(let code):
            return LocalizationHelper.text(en: "Server returned HTTP \(code).", tc: "伺服器回應錯誤 (HTTP \(code))。")
        case .decodingFailed(let detail):
            return LocalizationHelper.text(en: "Failed to parse bus data: \(detail)", tc: "無法解析巴士資料：\(detail)")
        case .networkUnavailable(let detail):
            return LocalizationHelper.text(en: "Network error: \(detail)", tc: "網絡錯誤：\(detail)")
        }
    }
}

/// Official Hong Kong General Holidays (2025–2027, gov.hk) plus Sundays for accurate NLB holiday fares.
public enum HKPublicHolidayCalendar {
    private static let hkDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Hong_Kong")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    public static let holidayDates: Set<String> = [
        // 2025
        "2025-01-01", "2025-01-29", "2025-01-30", "2025-01-31",
        "2025-04-04", "2025-04-18", "2025-04-19", "2025-04-21",
        "2025-05-01", "2025-05-05", "2025-05-31", "2025-07-01",
        "2025-10-01", "2025-10-07", "2025-10-29", "2025-12-25", "2025-12-26",
        // 2026
        "2026-01-01", "2026-02-17", "2026-02-18", "2026-02-19",
        "2026-04-03", "2026-04-04", "2026-04-06", "2026-04-07",
        "2026-05-01", "2026-05-25", "2026-06-19", "2026-07-01",
        "2026-09-26", "2026-10-01", "2026-10-19", "2026-12-25", "2026-12-26",
        // 2027
        "2027-01-01", "2027-02-06", "2027-02-08", "2027-02-09",
        "2027-03-26", "2027-03-27", "2027-03-29", "2027-04-05",
        "2027-05-01", "2027-05-13", "2027-06-09", "2027-07-01",
        "2027-09-16", "2027-10-01", "2027-10-08", "2027-12-25", "2027-12-27"
    ]

    public static func isPublicHolidayOrSunday(_ date: Date = Date()) -> Bool {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Hong_Kong") ?? .current
        if cal.component(.weekday, from: date) == 1 {
            return true
        }
        return holidayDates.contains(hkDateFormatter.string(from: date))
    }
}

/// Async/await networking client for KMB / LWB and Citybus public open-data APIs.
/// No API key is required for either operator.
public actor BusAPIService {
    public static let shared = BusAPIService()

    private let session: URLSession
    private let decoder: JSONDecoder

    private let kmbBaseURL = "https://data.etabus.gov.hk/v1/transport/kmb"
    private let ctbBaseURL = "https://rt.data.gov.hk"
    private let gmbBaseURL = "https://data.etagmb.gov.hk"
    private let tdGTFSBaseURL = "https://static.data.gov.hk/td/pt-headway-en"

    /// Safety buffer subtracted from bus ETAs so users arrive 30s early rather than late.
    private let busSafetyBufferSeconds: TimeInterval = -30

    /// Cached GMB route metadata keyed by `"\(routeId):\(routeSeq)"` for ETA display.
    private var gmbRouteMetaByKey: [String: GMBRouteMeta] = [:]

    /// Cached NLB stop -> route metadata for live ETA lookups.
    private var nlbStopRouteIds: [String: [String]] = [:]
    private var nlbRoutesById: [String: BusRoute] = [:]

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 60
            config.httpMaximumConnectionsPerHost = 12
            self.session = URLSession(configuration: config)
        }
        self.decoder = JSONDecoder()
    }

    // MARK: - KMB Stops & ETAs

    /// Fetches all KMB / LWB bus stops in a single request (~6,500 stops).
    public func fetchKMBStops() async throws -> [BusStop] {
        let response: KMBStopListResponse = try await getJSON("\(kmbBaseURL)/stop")
        return response.data.compactMap { $0.toBusStop(operator: .kmb) }
    }

    /// Fetches live ETAs for a single KMB stop (with -30s early safety buffer).
    public func fetchKMBETAs(stopId: String) async throws -> [BusETA] {
        let escaped = stopId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? stopId
        let response: KMBETAResponse = try await getJSON("\(kmbBaseURL)/stop-eta/\(escaped)")
        let buffered = response.data.map { Self.applyBuffer($0.toBusETA(stopId: stopId), seconds: busSafetyBufferSeconds) }
        return sortAndFilterETAs(buffered)
    }

    // MARK: - Citybus Stops & ETAs

    private struct KMBAllRouteStopsResponse: Codable, Sendable {
        let data: [KMBAllRouteStopRowDTO]
    }

    private struct KMBAllRouteStopRowDTO: Codable, Sendable {
        let route: String
        let bound: String
        let service_type: String
        let seq: String
        let stop: String
    }

    /// Fetches KMB's complete route-stop graph in ONE request (`/v1/transport/kmb/route-stop`).
    public func fetchKMBRouteStopsGraph() async -> (graph: [String: [String]], stopIndex: [String: [String]])? {
        guard let res: KMBAllRouteStopsResponse = try? await getJSON("\(kmbBaseURL)/route-stop"),
              !res.data.isEmpty else {
            return nil
        }
        var rowsByRoute: [String: [(seq: Int, stop: String)]] = [:]
        for row in res.data {
            let routeId = "KMB:\(row.route):\(row.bound):\(row.service_type)"
            let seqInt = Int(row.seq) ?? 0
            rowsByRoute[routeId, default: []].append((seqInt, row.stop))
        }
        var graph: [String: [String]] = [:]
        graph.reserveCapacity(rowsByRoute.count)
        var stopIndex: [String: [String]] = [:]

        for (routeId, rows) in rowsByRoute {
            let ordered = rows.sorted { $0.seq < $1.seq }
            var seqStops: [String] = []
            seqStops.reserveCapacity(ordered.count)
            for item in ordered {
                let comp = "KMB:\(item.stop)"
                if seqStops.last != comp {
                    seqStops.append(comp)
                }
            }
            guard !seqStops.isEmpty else { continue }
            graph[routeId] = seqStops
            for comp in seqStops {
                var list = stopIndex[comp] ?? []
                if !list.contains(routeId) {
                    list.append(routeId)
                    stopIndex[comp] = list
                }
            }
        }
        return (graph, stopIndex)
    }

    /// Fetches all Citybus (CTB) stops plus route-stop graph and stop-to-routes index.
    public func fetchCitybusNetworkData() async throws -> (stops: [BusStop], graph: [String: [String]], stopIndex: [String: [String]]) {
        let routeList: CitybusRouteListResponse = try await getJSON("\(ctbBaseURL)/v2/transport/citybus/route/CTB")
        let routes = Array(Set(routeList.data.map(\.route)))

        // 1. Collect all unique stop IDs and ordered route-stop sequences across inbound & outbound directions.
        var routeDirectionPairs: [(String, String)] = []
        routeDirectionPairs.reserveCapacity(routes.count * 2)
        for route in routes {
            routeDirectionPairs.append((route, "inbound"))
            routeDirectionPairs.append((route, "outbound"))
        }

        let routeStopBatches = await fetchWithConcurrencyLimit(items: routeDirectionPairs, maxConcurrent: 12) { pair -> (routeId: String, stops: [String]) in
            let (route, dir) = pair
            let escapedRoute = route.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? route
            let urlStr = "\(self.ctbBaseURL)/v2/transport/citybus/route-stop/CTB/\(escapedRoute)/\(dir)"
            guard let res: CitybusRouteStopResponse = try? await self.getJSON(urlStr) else {
                return ("CTB:\(route):\(dir)", [])
            }
            return ("CTB:\(route):\(dir)", res.data.map(\.stop))
        }

        var graph: [String: [String]] = [:]
        var stopIndex: [String: [String]] = [:]
        var uniqueStopIdSet = Set<String>()

        for batch in routeStopBatches where !batch.stops.isEmpty {
            var seqStops: [String] = []
            seqStops.reserveCapacity(batch.stops.count)
            for sid in batch.stops {
                uniqueStopIdSet.insert(sid)
                let comp = "CTB:\(sid)"
                if seqStops.last != comp {
                    seqStops.append(comp)
                }
            }
            graph[batch.routeId] = seqStops
            for comp in seqStops {
                var list = stopIndex[comp] ?? []
                if !list.contains(batch.routeId) {
                    list.append(batch.routeId)
                    stopIndex[comp] = list
                }
            }
        }

        let deduplicatedStopIds = Array(uniqueStopIdSet)

        // 2. Fetch stop metadata for each unique Citybus stop ID.
        let stops = await fetchWithConcurrencyLimit(items: deduplicatedStopIds, maxConcurrent: 12) { stopId -> BusStop? in
            let escaped = stopId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? stopId
            let urlStr = "\(self.ctbBaseURL)/v2/transport/citybus/stop/\(escaped)"
            guard let res: CitybusSingleStopResponse = try? await self.getJSON(urlStr) else {
                return nil
            }
            return res.data.toBusStop(operator: .citybus)
        }

        return (stops.compactMap { $0 }, graph, stopIndex)
    }

    /// Fetches all Citybus (CTB) stops by enumerating CTB routes -> route-stops -> stop details.
    public func fetchCitybusStops() async throws -> [BusStop] {
        try await fetchCitybusNetworkData().stops
    }

    /// Fetches live ETAs for a single Citybus stop using the batch stop-eta endpoint (with -30s early safety buffer).
    /// Uses `?lang=zh-hant` when Traditional Chinese is active, otherwise English.
    public func fetchCitybusETAs(stopId: String) async throws -> [BusETA] {
        let isTC = LocalizationHelper.isTraditionalChinese
        let langQuery = isTC ? "?lang=zh-hant" : "?lang=en"
        let escaped = stopId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? stopId
        let urlStr = "\(ctbBaseURL)/v1/transport/batch/stop-eta/CTB/\(escaped)\(langQuery)"
        let response: CitybusETAResponse = try await getJSON(urlStr)
        let buffered = response.data.map {
            Self.applyBuffer($0.toBusETA(stopId: stopId, isTraditionalChinese: isTC), seconds: busSafetyBufferSeconds)
        }
        return sortAndFilterETAs(buffered)
    }

    // MARK: - MTR Next Train ETAs

    /// Fetches live MTR train arrivals for all lines serving `stationCode`.
    public func fetchMTRETAs(stationCode: String) async throws -> [BusETA] {
        let lines = MTRStationDirectory.byCode[stationCode]?.lines ?? []
        guard !lines.isEmpty else { return [] }

        let allTrains = await fetchWithConcurrencyLimit(items: lines, maxConcurrent: 4) { lineCode -> [BusETA] in
            let urlStr = "\(self.ctbBaseURL)/v1/transport/mtr/getSchedule.php?line=\(lineCode)&sta=\(stationCode)"
            guard let res: MTRScheduleResponse = try? await self.getJSON(urlStr),
                  let stationData = res.data?["\(lineCode)-\(stationCode)"] else {
                return []
            }
            var items: [BusETA] = []
            if let up = stationData.UP {
                items.append(contentsOf: up.compactMap { $0.toBusETA(lineCode: lineCode, stationCode: stationCode, direction: "UP") })
            }
            if let down = stationData.DOWN {
                items.append(contentsOf: down.compactMap { $0.toBusETA(lineCode: lineCode, stationCode: stationCode, direction: "DOWN") })
            }
            return items
        }

        return sortAndFilterETAs(allTrains.flatMap { $0 })
    }

    // MARK: - MTR Light Rail (輕鐵 / LRT) Next Train ETAs

    /// Fetches live MTR Light Rail platform schedules for `stationId` (e.g. `"100"` for Siu Hong).
    public func fetchLRTETAs(stationId: String) async throws -> [BusETA] {
        let escaped = stationId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? stationId
        let urlStr = "\(ctbBaseURL)/v1/transport/mtr/lrt/getSchedule?station_id=\(escaped)"
        let response: LRTScheduleResponse = try await getJSON(urlStr)
        guard response.status == 1, let platforms = response.platform_list else {
            return []
        }

        let now = Date()
        var items: [BusETA] = []
        for platform in platforms {
            let platId = platform.platform_id ?? 1
            for (idx, train) in (platform.route_list ?? []).enumerated() {
                if let eta = train.toBusETA(stationId: stationId, platformId: platId, sequence: idx + 1, referenceNow: now) {
                    items.append(eta)
                }
            }
        }
        return sortAndFilterETAs(items)
    }

    // MARK: - NLB (New Lantao Bus / 新大嶼山巴士) Stops, Routes & ETAs

    public func setNLBMetadata(routes: [BusRoute], stopRouteIds: [String: [String]]) {
        self.nlbStopRouteIds = stopRouteIds
        self.nlbRoutesById = Dictionary(routes.map { ($0.direction, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Fetches NLB routes, stops, and route-stop sequences from `rt.data.gov.hk/v2/transport/nlb/`.
    public func fetchNLBStopsAndRoutes() async throws -> (stops: [BusStop], routes: [BusRoute], routeStopsGraph: [String: [String]], stopRouteIds: [String: [String]]) {
        let listRes: NLBRouteListResponse = try await getJSON("\(ctbBaseURL)/v2/transport/nlb/route.php?action=list")
        let rawRoutes = listRes.routes ?? []
        let routes = rawRoutes.map { $0.toBusRoute() }
        let isHoliday = HKPublicHolidayCalendar.isPublicHolidayOrSunday(Date())

        // Fetch stop lists with bounded concurrency = 6
        let stopBatches = await fetchWithConcurrencyLimit(items: routes, maxConcurrent: 6) { route -> (route: BusRoute, stops: [BusStop], fare: Double?, boardableStopIds: Set<String>) in
            let urlStr = "\(self.ctbBaseURL)/v2/transport/nlb/stop.php?action=list&routeId=\(route.direction)"
            guard let res: NLBStopListResponse = try? await self.getJSON(urlStr),
                  let rawStops = res.stops else {
                return (route, [], nil, [])
            }
            let stops = rawStops.compactMap { $0.toBusStop() }
            let fareStr = isHoliday ? (rawStops.first?.fareHoliday ?? rawStops.first?.fare) : rawStops.first?.fare
            let fare = fareStr.flatMap(Double.init)
            var boardable = Set<String>()
            for (idx, raw) in rawStops.enumerated() where idx < rawStops.count - 1 {
                boardable.insert(String(raw.stopId))
            }
            return (route, stops, fare, boardable)
        }

        var stopsById: [String: BusStop] = [:]
        var enrichedRoutes: [BusRoute] = []
        var graph: [String: [String]] = [:]
        var stopToRoutes: [String: [String]] = [:]

        for batch in stopBatches {
            var r = batch.route
            if let f = batch.fare, f > 0 {
                r.fullFareHKD = f
            }
            enrichedRoutes.append(r)

            if !batch.stops.isEmpty {
                graph[r.id] = batch.stops.map { "NLB:\($0.stopId)" }
                for s in batch.stops {
                    if stopsById[s.stopId] == nil {
                        stopsById[s.stopId] = s
                    }
                    // Exclude terminal drop-off-only stop from boarding ETA index
                    if batch.boardableStopIds.contains(s.stopId) {
                        var list = stopToRoutes[s.stopId] ?? []
                        if !list.contains(r.direction) {
                            list.append(r.direction)
                            stopToRoutes[s.stopId] = list
                        }
                    }
                }
            }
        }

        self.nlbStopRouteIds = stopToRoutes
        self.nlbRoutesById = Dictionary(enrichedRoutes.map { ($0.direction, $0) }, uniquingKeysWith: { first, _ in first })
        return (Array(stopsById.values), enrichedRoutes, graph, stopToRoutes)
    }

    /// Fetches live NLB ETAs for a stop across all NLB routes known to serve `stopId` (with -30s safety buffer).
    public func fetchNLBETAs(stopId: String, routeIds: [String]? = nil) async throws -> [BusETA] {
        // Lazy-load cached NLB metadata when called from Widget Extension or Siri Intents
        if nlbStopRouteIds.isEmpty || nlbRoutesById.isEmpty,
           let cached = await StopCacheService.shared.loadNLBMetadata() {
            nlbStopRouteIds = cached.bundle.stopRouteIds
            nlbRoutesById = Dictionary(cached.bundle.routes.map { ($0.direction, $0) }, uniquingKeysWith: { first, _ in first })
        }
        let targets = routeIds ?? nlbStopRouteIds[stopId] ?? []
        guard !targets.isEmpty else { return [] }
        let lang = LocalizationHelper.isTraditionalChinese ? "zh" : "en"
        let routesSnapshot = nlbRoutesById
        let bufferSecs = busSafetyBufferSeconds

        let batches = await fetchWithConcurrencyLimit(items: Array(targets.prefix(12)), maxConcurrent: 4) { rid -> [BusETA] in
            let urlStr = "\(self.ctbBaseURL)/v2/transport/nlb/stop.php?action=estimatedArrivals&routeId=\(rid)&stopId=\(stopId)&language=\(lang)"
            guard let res: NLBETAResponse = try? await self.getJSON(urlStr),
                  let arrivals = res.estimatedArrivals else {
                return []
            }
            let routeMeta = routesSnapshot[rid]
            let routeNo = routeMeta?.routeCode ?? rid
            let destEN = routeMeta?.destEN ?? ""
            let destTC = routeMeta?.destTC ?? ""
            return arrivals.enumerated().compactMap { idx, dto in
                guard let eta = dto.toBusETA(routeNo: routeNo, routeId: rid, stopId: stopId, destEN: destEN, destTC: destTC, sequence: idx + 1) else {
                    return nil
                }
                return Self.applyBuffer(eta, seconds: bufferSecs)
            }
        }
        return sortAndFilterETAs(batches.flatMap { $0 })
    }

    // MARK: - HK Tramways (叮叮) ETAs

    /// Returns tram ETAs (deterministic headway fallback since `data.gov.hk` has no live tram ETA feed).
    public func fetchTramETAs(stopId: String) async -> [BusETA] {
        return sortAndFilterETAs(TramDirectory.scheduledETAs(forStopId: stopId))
    }

    // MARK: - Ferries (天星小輪 / 新渡輪 / 港九小輪) ETAs

    /// Returns scheduled origin-pier departures for all ferries, enriched on HKKF piers with
    /// honest live en-route status (since `hkkfeta.com` reports destination arrival of an already-departed boat).
    public func fetchFerryETAs(stopId: String) async -> [BusETA] {
        var scheduled = FerryDirectory.scheduledETAs(forPierId: stopId, includeHKKFFallback: true)
        let hkkfQueries = FerryDirectory.hkkfQueries(forPierId: stopId)
        guard !hkkfQueries.isEmpty else {
            return sortAndFilterETAs(scheduled)
        }

        let liveBatches = await fetchWithConcurrencyLimit(items: hkkfQueries, maxConcurrent: 3) { query -> [(routeCode: String, dirCode: String, arrHHMM: String?, fallbackRow: BusETA)] in
            guard let rid = query.spec.hkkfRouteId else { return [] }
            let urlStr = "https://www.hkkfeta.com/opendata/eta/\(rid)/\(query.apiDirection)"
            guard let res: HKKFETAResponse = try? await self.getJSON(urlStr),
                  let entries = res.data else {
                return []
            }
            let dirCode = (query.apiDirection == "inbound") ? "I" : "O"
            return entries.enumerated().compactMap { idx, dto in
                guard let row = dto.toBusETA(
                    routeCode: query.spec.routeCode,
                    pierId: stopId,
                    destEN: query.destEN,
                    destTC: query.destTC,
                    sequence: idx + 1
                ) else {
                    return nil
                }
                return (query.spec.routeCode, dirCode, dto.formattedArrivalHHMM, row)
            }
        }

        let liveEntries = liveBatches.flatMap { $0 }
        var fallbackStatusRows: [BusETA] = []
        var liveByKey: [String: (arrHHMM: String?, fallbackRow: BusETA)] = [:]
        for item in liveEntries {
            let key = "\(item.routeCode):\(item.dirCode)"
            if liveByKey[key] == nil {
                liveByKey[key] = (item.arrHHMM, item.fallbackRow)
            }
        }

        for (key, info) in liveByKey {
            let parts = key.split(separator: ":")
            guard parts.count == 2 else { continue }
            let routeCode = String(parts[0])
            let dirCode = String(parts[1])
            if let matchIdx = scheduled.firstIndex(where: { $0.route == routeCode && $0.direction == dirCode }) {
                let base = scheduled[matchIdx]
                let extraEN = info.arrHHMM.map { " • Live: prev sailing arr dest \($0)" } ?? ""
                let extraTC = info.arrHHMM.map { " • 實時：前班預計 \($0) 抵終點" } ?? ""
                scheduled[matchIdx] = BusETA(
                    id: base.id,
                    busOperator: base.busOperator,
                    route: base.route,
                    direction: base.direction,
                    destinationEN: base.destinationEN,
                    destinationTC: base.destinationTC,
                    etaDate: base.etaDate,
                    remarksEN: base.remarksEN + extraEN,
                    remarksTC: base.remarksTC + extraTC,
                    etaSequence: base.etaSequence,
                    isEstimated: base.isEstimated
                )
            } else {
                fallbackStatusRows.append(info.fallbackRow)
            }
        }

        return sortAndFilterETAs(scheduled + fallbackStatusRows)
    }

    // MARK: - Green Minibus (GMB / 小巴) Stops, Routes & ETAs

    public func setGMBRouteMeta(_ meta: [String: GMBRouteMeta]) {
        self.gmbRouteMetaByKey = meta
    }

    public func getGMBRouteMeta() -> [String: GMBRouteMeta] {
        self.gmbRouteMetaByKey
    }

    /// Fetches all GMB stops, routes, metadata, route-stop graph, and stop-to-routes index across HKI, KLN, and NT.
    public func fetchGMBStopsAndRoutes() async throws -> (stops: [BusStop], routes: [BusRoute], meta: [String: GMBRouteMeta], graph: [String: [String]], stopIndex: [String: [String]]) {
        let regions = ["HKI", "KLN", "NT"]
        var regionRoutes: [(String, String)] = []
        for region in regions {
            if let res: GMBRegionalRoutesResponse = try? await getJSON("\(gmbBaseURL)/route/\(region)") {
                for code in res.data.routes {
                    regionRoutes.append((region, code))
                }
            }
        }

        // Fetch route details (gives route_id, directions, and headways first/last times)
        // Use conservative concurrency (3) to respect CloudFront WAF rate limits on data.etagmb.gov.hk.
        let detailBatches = await fetchWithConcurrencyLimit(items: regionRoutes, maxConcurrent: 3) { pair in
            try? await Task.sleep(nanoseconds: 80_000_000)
            let (region, code) = pair
            let escaped = code.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? code
            let urlStr = "\(self.gmbBaseURL)/route/\(region)/\(escaped)"
            return (try? await self.getJSON(urlStr) as GMBRouteDetailResponse)?.data ?? []
        }
        let allDetails = detailBatches.flatMap { $0 }

        var routes: [BusRoute] = []
        var metaMap: [String: GMBRouteMeta] = [:]
        var routeSeqPairs: [(routeId: Int, seq: Int)] = []

        for detail in allDetails {
            for dir in detail.directions {
                let key = "\(detail.route_id):\(dir.route_seq)"
                metaMap[key] = GMBRouteMeta(
                    routeId: detail.route_id,
                    routeCode: detail.route_code,
                    destEN: dir.dest_en,
                    destTC: dir.dest_tc,
                    routeSeq: dir.route_seq
                )
                routeSeqPairs.append((detail.route_id, dir.route_seq))

                let times = Self.extractGMBFirstLastTimes(from: dir.headways)
                routes.append(
                    BusRoute(
                        id: "GMB:\(detail.route_id):\(dir.route_seq)",
                        busOperator: .gmb,
                        routeCode: detail.route_code,
                        direction: String(dir.route_seq),
                        serviceType: "1",
                        originEN: dir.orig_en,
                        originTC: dir.orig_tc,
                        destEN: dir.dest_en,
                        destTC: dir.dest_tc,
                        firstBusTime: times.first,
                        lastBusTime: times.last,
                        gmbRouteId: detail.route_id,
                        gmbRegion: detail.region
                    )
                )
            }
        }
        self.gmbRouteMetaByKey = metaMap

        // Fetch route-stops to collect stop names, unique stop_ids, graph & stop index
        let stopItemsBatches = await fetchWithConcurrencyLimit(items: routeSeqPairs, maxConcurrent: 3) { pair -> (routeId: String, items: [GMBRouteStopItemDTO]) in
            try? await Task.sleep(nanoseconds: 80_000_000)
            let urlStr = "\(self.gmbBaseURL)/route-stop/\(pair.routeId)/\(pair.seq)"
            let items = (try? await self.getJSON(urlStr) as GMBRouteStopResponse)?.data.route_stops ?? []
            return ("GMB:\(pair.routeId):\(pair.seq)", items)
        }

        var stopNamesById: [Int: (en: String, tc: String)] = [:]
        var graph: [String: [String]] = [:]
        var stopIndex: [String: [String]] = [:]

        for batch in stopItemsBatches where !batch.items.isEmpty {
            let ordered = batch.items.sorted { $0.stop_seq < $1.stop_seq }
            var seqStops: [String] = []
            seqStops.reserveCapacity(ordered.count)
            for item in ordered {
                if stopNamesById[item.stop_id] == nil {
                    stopNamesById[item.stop_id] = (item.name_en, item.name_tc)
                }
                let comp = "GMB:\(item.stop_id)"
                if seqStops.last != comp {
                    seqStops.append(comp)
                }
            }
            graph[batch.routeId] = seqStops
            for comp in seqStops {
                var list = stopIndex[comp] ?? []
                if !list.contains(batch.routeId) {
                    list.append(batch.routeId)
                    stopIndex[comp] = list
                }
            }
        }

        let immutableStopNames = stopNamesById
        let uniqueStopIds = Array(immutableStopNames.keys)
        let stops = await fetchWithConcurrencyLimit(items: uniqueStopIds, maxConcurrent: 3) { stopId -> BusStop? in
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard let res: GMBStopDetailResponse = try? await self.getJSON("\(self.gmbBaseURL)/stop/\(stopId)") else {
                return nil
            }
            let names = immutableStopNames[stopId] ?? ("GMB Stop \(stopId)", "小巴站 \(stopId)")
            let coords = res.data.coordinates.wgs84
            return BusStop(
                stopId: String(stopId),
                busOperator: .gmb,
                nameEN: names.en,
                nameTC: names.tc,
                latitude: coords.latitude,
                longitude: coords.longitude
            )
        }

        return (stops.compactMap { $0 }, routes, metaMap, graph, stopIndex)
    }

    /// Fetches live GMB (小巴) ETAs for one stop (with -30s early safety buffer).
    public func fetchGMBETAs(stopId: String) async throws -> [BusETA] {
        // Lazy-load GMB metadata when called from Widget Extension or Siri Intents
        if gmbRouteMetaByKey.isEmpty,
           let cachedMeta = await StopCacheService.shared.loadGMBRouteMeta() {
            gmbRouteMetaByKey = cachedMeta
        }
        let escaped = stopId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? stopId
        let response: GMBEtaStopResponse
        do {
            response = try await getJSON("\(gmbBaseURL)/eta/stop/\(escaped)")
        } catch BusAPIError.httpError(let code) where code == 403 || code == 429 {
            throw BusAPIError.networkUnavailable(
                LocalizationHelper.text(
                    en: "Minibus API is temporarily rate-limited (HTTP \(code)). Please retry in a minute.",
                    tc: "小巴 API 暫時受流量限制 (HTTP \(code))，請稍後再試。"
                )
            )
        }

        var items: [BusETA] = []
        for entry in response.data {
            if entry.enabled == false { continue }
            let meta = gmbRouteMetaByKey["\(entry.route_id):\(entry.route_seq)"]
            let routeCode = meta?.routeCode ?? "\(entry.route_id)"
            let destEN = meta?.destEN ?? ""
            let destTC = meta?.destTC ?? ""

            for etaItem in entry.eta ?? [] {
                let parsed = ETADateParser.parse(etaItem.timestamp)
                let buffered = parsed?.addingTimeInterval(busSafetyBufferSeconds)
                let seq = etaItem.eta_seq ?? 0
                let eta = BusETA(
                    id: "GMB:\(stopId):\(entry.route_id):\(entry.route_seq):\(seq):\(etaItem.timestamp ?? "")",
                    busOperator: .gmb,
                    route: routeCode,
                    direction: String(entry.route_seq),
                    destinationEN: destEN,
                    destinationTC: destTC,
                    etaDate: buffered,
                    remarksEN: etaItem.remarks_en ?? "",
                    remarksTC: etaItem.remarks_tc ?? "",
                    etaSequence: seq
                )
                items.append(eta)
            }
        }
        return sortAndFilterETAs(items)
    }

    private static func extractGMBFirstLastTimes(from headways: [GMBHeadwayDTO]?) -> (first: String?, last: String?) {
        guard let headways, !headways.isEmpty else { return (nil, nil) }
        let starts = headways.compactMap { $0.start_time?.prefix(5) }.map(String.init)
        let ends = headways.compactMap { $0.end_time?.prefix(5) }.map(String.init)
        return (starts.min(), ends.max())
    }

    // MARK: - Routes, Stops-by-Route & First/Last Bus Schedules

    /// Fetches KMB + Citybus routes enriched with Transport Department GTFS first/last bus times.
    public func fetchBusRoutesWithSchedules() async -> [BusRoute] {
        async let kmbReq: KMBRouteListResponse? = try? getJSON("\(kmbBaseURL)/route/")
        async let ctbReq: CitybusFullRouteListResponse? = try? getJSON("\(ctbBaseURL)/v2/transport/citybus/route/CTB")
        async let gtfsBounds = fetchTDGTFSFirstLastTimes()

        let (kmbRes, ctbRes, firstLastByOpRoute) = await (kmbReq, ctbReq, gtfsBounds)
        var routes: [BusRoute] = []

        if let kmbData = kmbRes?.data {
            for dto in kmbData {
                var r = dto.toBusRoute()
                if let times = firstLastByOpRoute["KMB:\(dto.route)"] {
                    r.firstBusTime = times.first
                    r.lastBusTime = times.last
                }
                routes.append(r)
            }
        }

        if let ctbData = ctbRes?.data {
            for dto in ctbData {
                let times = firstLastByOpRoute["CTB:\(dto.route)"]
                for dir in ["outbound", "inbound"] {
                    routes.append(
                        BusRoute(
                            id: "CTB:\(dto.route):\(dir)",
                            busOperator: .citybus,
                            routeCode: dto.route,
                            direction: dir,
                            serviceType: "1",
                            originEN: dir == "outbound" ? dto.orig_en : dto.dest_en,
                            originTC: dir == "outbound" ? dto.orig_tc : dto.dest_tc,
                            destEN: dir == "outbound" ? dto.dest_en : dto.orig_en,
                            destTC: dir == "outbound" ? dto.dest_tc : dto.orig_tc,
                            firstBusTime: times?.first,
                            lastBusTime: times?.last
                        )
                    )
                }
            }
        }

        return routes
    }

    /// Fetches ordered stops along a specific route for Route Search detail view.
    public func fetchRouteStops(for route: BusRoute, allStopsByCompositeId: [String: BusStop]) async -> [BusStop] {
        switch route.busOperator {
        case .kmb:
            let bound = route.direction == "I" ? "inbound" : "outbound"
            let urlStr = "\(kmbBaseURL)/route-stop/\(route.routeCode)/\(bound)/\(route.serviceType)"
            guard let res: KMBRouteStopResponse = try? await getJSON(urlStr) else { return [] }
            return res.data.compactMap { allStopsByCompositeId["KMB:\($0.stop)"] }

        case .citybus:
            let urlStr = "\(ctbBaseURL)/v2/transport/citybus/route-stop/CTB/\(route.routeCode)/\(route.direction)"
            guard let res: CitybusRouteStopResponse = try? await getJSON(urlStr) else { return [] }
            return res.data.compactMap { allStopsByCompositeId["CTB:\($0.stop)"] }

        case .gmb:
            guard let gmbId = route.gmbRouteId else { return [] }
            let urlStr = "\(gmbBaseURL)/route-stop/\(gmbId)/\(route.direction)"
            guard let res: GMBRouteStopResponse = try? await getJSON(urlStr) else { return [] }
            return res.data.route_stops.compactMap { allStopsByCompositeId["GMB:\($0.stop_id)"] }

        case .nlb:
            let urlStr = "\(ctbBaseURL)/v2/transport/nlb/stop.php?action=list&routeId=\(route.direction)"
            guard let res: NLBStopListResponse = try? await getJSON(urlStr),
                  let rawStops = res.stops else { return [] }
            return rawStops.compactMap { dto in
                allStopsByCompositeId["NLB:\(dto.stopId)"] ?? dto.toBusStop()
            }

        case .tram:
            return (TramDirectory.routeStopsGraph[route.id] ?? []).compactMap { allStopsByCompositeId[$0] }

        case .ferry:
            return (FerryDirectory.routeStopsGraph[route.id] ?? []).compactMap { allStopsByCompositeId[$0] }

        case .mtr, .lrt:
            return []
        }
    }

    /// Fetches the earliest upcoming ETA for every stop along `route` (keyed by `BusStop.id`, with -30s safety buffer).
    public func fetchNextETAsAlongRoute(for route: BusRoute, stops: [BusStop]) async -> [String: BusETA] {
        guard !stops.isEmpty else { return [:] }

        switch route.busOperator {
        case .kmb:
            let escapedRoute = route.routeCode.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? route.routeCode
            let urlStr = "\(kmbBaseURL)/route-eta/\(escapedRoute)/\(route.serviceType)"
            guard let res: KMBETAResponse = try? await getJSON(urlStr) else { return [:] }

            let matching = res.data.filter { ($0.dir ?? "") == route.direction }
            var etasBySeq: [Int: [BusETA]] = [:]
            for dto in matching {
                guard let seq = dto.seq, seq >= 1, seq <= stops.count else { continue }
                let stop = stops[seq - 1]
                let buffered = Self.applyBuffer(dto.toBusETA(stopId: stop.stopId), seconds: busSafetyBufferSeconds)
                etasBySeq[seq, default: []].append(buffered)
            }

            var result: [String: BusETA] = [:]
            for (seq, list) in etasBySeq {
                if let earliest = sortAndFilterETAs(list).first(where: { $0.etaDate != nil }) ?? sortAndFilterETAs(list).first {
                    result[stops[seq - 1].id] = earliest
                }
            }
            return result

        case .citybus:
            let pairs = await fetchWithConcurrencyLimit(items: stops, maxConcurrent: 8) { stop -> (String, BusETA)? in
                let ctbId = stop.members.first(where: { $0.busOperator == .citybus })?.stopId ?? stop.stopId
                guard let etas = try? await self.fetchCitybusETAs(stopId: ctbId) else { return nil }
                let routeMatches = etas.filter { $0.route == route.routeCode }
                guard let earliest = routeMatches.first(where: { $0.etaDate != nil }) ?? routeMatches.first else {
                    return nil
                }
                return (stop.id, earliest)
            }
            return Dictionary(pairs.compactMap { $0 }, uniquingKeysWith: { first, _ in first })

        case .gmb:
            let pairs = await fetchWithConcurrencyLimit(items: stops, maxConcurrent: 3) { stop -> (String, BusETA)? in
                try? await Task.sleep(nanoseconds: 60_000_000)
                guard let etas = try? await self.fetchGMBETAs(stopId: stop.stopId) else { return nil }
                let routeMatches = etas.filter { $0.route == route.routeCode }
                guard let earliest = routeMatches.first(where: { $0.etaDate != nil }) ?? routeMatches.first else {
                    return nil
                }
                return (stop.id, earliest)
            }
            return Dictionary(pairs.compactMap { $0 }, uniquingKeysWith: { first, _ in first })

        case .lrt:
            let pairs = await fetchWithConcurrencyLimit(items: stops, maxConcurrent: 6) { stop -> (String, BusETA)? in
                guard let etas = try? await self.fetchLRTETAs(stationId: stop.stopId) else { return nil }
                let routeMatches = etas.filter { $0.route == route.routeCode }
                guard let earliest = routeMatches.first(where: { $0.etaDate != nil }) ?? routeMatches.first else {
                    return nil
                }
                return (stop.id, earliest)
            }
            return Dictionary(pairs.compactMap { $0 }, uniquingKeysWith: { first, _ in first })

        case .nlb:
            let pairs = await fetchWithConcurrencyLimit(items: stops, maxConcurrent: 4) { stop -> (String, BusETA)? in
                guard let etas = try? await self.fetchNLBETAs(stopId: stop.stopId, routeIds: [route.direction]),
                      let earliest = etas.first(where: { $0.etaDate != nil }) ?? etas.first else {
                    return nil
                }
                return (stop.id, earliest)
            }
            return Dictionary(pairs.compactMap { $0 }, uniquingKeysWith: { first, _ in first })

        case .mtr, .tram, .ferry:
            return [:]
        }
    }

    /// Parses TD GTFS `routes.txt`, `trips.txt`, and `frequencies.txt` to compute first & last bus times.
    private func fetchTDGTFSFirstLastTimes() async -> [String: (first: String, last: String)] {
        async let routesCSV = getText("\(tdGTFSBaseURL)/routes.txt")
        async let tripsCSV = getText("\(tdGTFSBaseURL)/trips.txt")
        async let freqCSV = getText("\(tdGTFSBaseURL)/frequencies.txt")

        guard let rText = await routesCSV,
              let tText = await tripsCSV,
              let fText = await freqCSV else {
            return [:]
        }

        // 1. Map route_id -> [(operator, routeShortName)]
        var routeIdToKeys: [String: [String]] = [:]
        for line in rText.split(whereSeparator: \.isNewline).dropFirst() {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }
            let routeId = String(cols[0]).trimmingCharacters(in: .whitespaces)
            let agency = String(cols[1]).trimmingCharacters(in: .whitespaces)
            let shortName = String(cols[2]).trimmingCharacters(in: .whitespaces)
            var keys: [String] = []
            if agency.contains("KMB") || agency.contains("LWB") {
                keys.append("KMB:\(shortName)")
            }
            if agency.contains("CTB") {
                keys.append("CTB:\(shortName)")
            }
            if !keys.isEmpty {
                routeIdToKeys[routeId] = keys
            }
        }

        // 2. Map trip_id -> route_id
        var tripToRouteId: [String: String] = [:]
        for line in tText.split(whereSeparator: \.isNewline).dropFirst() {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }
            let routeId = String(cols[0]).trimmingCharacters(in: .whitespaces)
            let tripId = String(cols[2]).trimmingCharacters(in: .whitespaces)
            if routeIdToKeys[routeId] != nil {
                tripToRouteId[tripId] = routeId
            }
        }

        // 3. Aggregate min(start_time) and max(end_time) per operator+route
        var result: [String: (first: String, last: String)] = [:]
        for line in fText.split(whereSeparator: \.isNewline).dropFirst() {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }
            let tripId = String(cols[0]).trimmingCharacters(in: .whitespaces)
            guard let routeId = tripToRouteId[tripId],
                  let keys = routeIdToKeys[routeId] else { continue }

            let start = String(cols[1].prefix(5))
            let end = String(cols[2].prefix(5))
            for key in keys {
                if let existing = result[key] {
                    result[key] = (min(existing.first, start), max(existing.last, end))
                } else {
                    result[key] = (start, end)
                }
            }
        }
        return result
    }

    private func getText(_ urlString: String) async -> String? {
        guard let url = URL(string: urlString),
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private nonisolated static func applyBuffer(_ eta: BusETA, seconds: TimeInterval) -> BusETA {
        guard let date = eta.etaDate else { return eta }
        return BusETA(
            id: eta.id,
            busOperator: eta.busOperator,
            route: eta.route,
            direction: eta.direction,
            destinationEN: eta.destinationEN,
            destinationTC: eta.destinationTC,
            etaDate: date.addingTimeInterval(seconds),
            remarksEN: eta.remarksEN,
            remarksTC: eta.remarksTC,
            etaSequence: eta.etaSequence
        )
    }

    // MARK: - Unified ETA Entrypoint

    public func fetchETAs(for stop: BusStop) async throws -> [BusETA] {
        let members = stop.members.isEmpty
            ? [BusStopMember(stopId: stop.stopId, busOperator: stop.busOperator)]
            : stop.members

        if members.count == 1, let single = members.first {
            return try await fetchMemberETAs(single)
        }

        // Combined stop (e.g. KMB + Citybus): fetch all member operators in parallel.
        let batches = await fetchWithConcurrencyLimit(items: members, maxConcurrent: 4) { member -> [BusETA] in
            (try? await self.fetchMemberETAs(member)) ?? []
        }
        return sortAndFilterETAs(batches.flatMap { $0 })
    }

    private func fetchMemberETAs(_ member: BusStopMember) async throws -> [BusETA] {
        switch member.busOperator {
        case .kmb:
            return try await fetchKMBETAs(stopId: member.stopId)
        case .citybus:
            return try await fetchCitybusETAs(stopId: member.stopId)
        case .gmb:
            return try await fetchGMBETAs(stopId: member.stopId)
        case .nlb:
            return try await fetchNLBETAs(stopId: member.stopId)
        case .mtr:
            return try await fetchMTRETAs(stationCode: member.stopId)
        case .lrt:
            return try await fetchLRTETAs(stationId: member.stopId)
        case .tram:
            return await fetchTramETAs(stopId: member.stopId)
        case .ferry:
            return await fetchFerryETAs(stopId: member.stopId)
        }
    }

    // MARK: - Helpers

    private func getJSON<T: Decodable>(_ urlString: String) async throws -> T {
        guard let url = URL(string: urlString) else {
            throw BusAPIError.invalidURL
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw BusAPIError.networkUnavailable(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw BusAPIError.httpError(statusCode: http.statusCode)
        }

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw BusAPIError.decodingFailed(error.localizedDescription)
        }
    }

    /// Sorts ETAs by arrival time ascending, drops stale ETAs (>60s in the past),
    /// and deduplicates same-operator/route/direction entries arriving in the same minute.
    private func sortAndFilterETAs(_ etas: [BusETA]) -> [BusETA] {
        let cutoff = Date().addingTimeInterval(-60)
        let sorted = etas
            .filter { eta in
                guard let date = eta.etaDate else { return true }
                return date >= cutoff
            }
            .sorted { lhs, rhs in
                switch (lhs.etaDate, rhs.etaDate) {
                case let (l?, r?):
                    if l != r { return l < r }
                    if lhs.etaSequence != rhs.etaSequence { return lhs.etaSequence < rhs.etaSequence }
                    return lhs.route.localizedStandardCompare(rhs.route) == .orderedAscending
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    return lhs.route.localizedStandardCompare(rhs.route) == .orderedAscending
                }
            }

        // Preserve bunched buses arriving in the same minute — only collapse true duplicate entries (≤15s apart)
        var kept: [BusETA] = []
        kept.reserveCapacity(sorted.count)
        for eta in sorted {
            if let date = eta.etaDate {
                let isDuplicate = kept.contains { existing in
                    existing.busOperator == eta.busOperator
                        && existing.route == eta.route
                        && existing.direction == eta.direction
                        && existing.etaDate.map { abs($0.timeIntervalSince(date)) <= 15 } == true
                }
                if isDuplicate { continue }
            }
            kept.append(eta)
        }
        return kept
    }

    /// Runs async work over `items` with a bounded number of concurrent child tasks.
    private func fetchWithConcurrencyLimit<Input: Sendable, Output: Sendable>(
        items: [Input],
        maxConcurrent: Int,
        operation: @Sendable @escaping (Input) async -> Output
    ) async -> [Output] {
        await withTaskGroup(of: Output.self) { group in
            var results: [Output] = []
            results.reserveCapacity(items.count)
            var iterator = items.makeIterator()

            for _ in 0..<min(maxConcurrent, items.count) {
                if let next = iterator.next() {
                    group.addTask { await operation(next) }
                }
            }

            while let result = await group.next() {
                results.append(result)
                if let next = iterator.next() {
                    group.addTask { await operation(next) }
                }
            }
            return results
        }
    }
}
