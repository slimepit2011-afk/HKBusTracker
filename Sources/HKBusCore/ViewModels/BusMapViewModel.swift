import CoreLocation
import Foundation
import MapKit

/// Main MVVM ViewModel shared across iOS and macOS.
/// Manages stop loading/caching across all 5 HK transit modes (KMB, Citybus, GMB, MTR, Light Rail),
/// O(1) 2D spatial grid indexing for 60fps MapKit viewport & nearby queries, smart search, and 30s live ETA polling.
@MainActor
public final class BusMapViewModel: ObservableObject {
    // MARK: - Published State

    @Published public private(set) var allStops: [BusStop] = []
    @Published public private(set) var visibleStops: [BusStop] = []
    @Published public private(set) var visibleClusters: [MapStopCluster] = []
    @Published public private(set) var isClusteredView: Bool = false
    @Published public private(set) var allRoutes: [BusRoute] = []
    @Published public private(set) var isLoadingStops: Bool = false
    @Published public private(set) var stopLoadError: String?

    @Published public var searchText: String = "" {
        didSet {
            guard searchText != oldValue else { return }
            searchDebounceTask?.cancel()
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                debouncedSearchText = ""
                cachedStopSearchKey = ""
                cachedRouteSearchKey = ""
                return
            }
            let current = searchText
            searchDebounceTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled, let self else { return }
                self.debouncedSearchText = current
            }
        }
    }
    @Published public private(set) var debouncedSearchText: String = ""
    @Published public var selectedOperatorFilter: BusOperator? = nil
    @Published public private(set) var isRefreshingTransitDatabase: Bool = false
    @Published public private(set) var lastTransitDatabaseRefresh: Date?

    @Published public var selectedStop: BusStop?
    @Published public var selectedRoute: BusRoute?
    @Published public private(set) var selectedRouteStops: [BusStop] = []
    @Published public private(set) var selectedRoutePolyline: [RoutePoint] = []
    @Published public private(set) var routeStopETAs: [String: BusETA] = [:]
    @Published public private(set) var isLoadingRouteStops: Bool = false
    @Published public private(set) var isLoadingRouteETAs: Bool = false

    @Published public private(set) var etas: [BusETA] = []
    @Published public private(set) var isLoadingETAs: Bool = false
    @Published public private(set) var etaError: String?
    @Published public private(set) var lastETARefresh: Date?

    // Default Hong Kong region (Tsim Sha Tsui / Victoria Harbour)
    public static let hongKongDefaultRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 22.3027, longitude: 114.1772),
        span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
    )

    // MARK: - Dependencies & Spatial Index

    private let apiService: BusAPIService
    private let cacheService: StopCacheService
    private let maxVisibleAnnotations: Int
    private let etaRefreshIntervalSeconds: UInt64

    private var currentRegion: MKCoordinateRegion = hongKongDefaultRegion
    private var kmbStops: [BusStop] = []
    private var citybusStops: [BusStop] = []
    private var gmbStops: [BusStop] = []
    private var nlbStops: [BusStop] = []
    private let mtrStations: [BusStop] = MTRStationDirectory.busStops
    private let lrtStations: [BusStop] = LightRailDirectory.busStops
    private let tramStops: [BusStop] = TramDirectory.busStops
    private let ferryStops: [BusStop] = FerryDirectory.busStops
    private var stopsById: [String: BusStop] = [:]

    /// 2D Spatial Grid Index (`0.005°` ≈ 550m cells) for sub-millisecond viewport & nearest-stop queries.
    private let spatialCellSize: Double = 0.005
    private var spatialGrid: [Int64: [BusStop]] = [:]

    private var busRoutes: [BusRoute] = []
    private var gmbRoutes: [BusRoute] = []
    private var nlbRoutes: [BusRoute] = []
    private var nlbRouteStopsGraph: [String: [String]] = [:]
    public private(set) var routesById: [String: BusRoute] = [:]
    private var routesByOpAndCode: [String: [BusRoute]] = [:]
    private var stopRoutesIndex: [String: [String]] = [:]
    private var baseRouteStopsGraph: [String: [String]] = [:]
    public private(set) var routeStopsGraph: [String: [String]] = [:]
    private var roadSnapTask: Task<Void, Never>?
    private var weeklyCrawlTask: Task<Void, Never>?
    private let lastHeavyCrawlDefaultsKey = "hkbus.lastHeavyCrawlAt"

    private var regionDebounceTask: Task<Void, Never>?
    private var searchDebounceTask: Task<Void, Never>?
    private var etaRefreshTask: Task<Void, Never>?
    private var cachedStopSearchKey: String = ""
    private var cachedStopSearchResults: [BusStop] = []
    private var cachedRouteSearchKey: String = ""
    private var cachedRouteSearchResults: [BusRoute] = []
    private var cachedNearestAnchor: CLLocation?
    private var cachedNearestCount: Int = -1
    private var cachedNearestFilter: BusOperator?
    private var cachedNearestResults: [(stop: BusStop, distance: CLLocationDistance)] = []

    public init(
        apiService: BusAPIService = .shared,
        cacheService: StopCacheService = .shared,
        maxVisibleAnnotations: Int = 260,
        etaRefreshIntervalSeconds: UInt64 = 30
    ) {
        self.apiService = apiService
        self.cacheService = cacheService
        self.maxVisibleAnnotations = maxVisibleAnnotations
        self.etaRefreshIntervalSeconds = etaRefreshIntervalSeconds
    }

    // MARK: - Spatial Grid Keying

    private func gridKey(row: Int, col: Int) -> Int64 {
        (Int64(row) << 32) | Int64(UInt32(bitPattern: Int32(col)))
    }

    private func rebuildSpatialGrid() {
        var grid: [Int64: [BusStop]] = [:]
        grid.reserveCapacity(1200)
        for stop in allStops {
            let r = Int(floor(stop.latitude / spatialCellSize))
            let c = Int(floor(stop.longitude / spatialCellSize))
            grid[gridKey(row: r, col: c), default: []].append(stop)
        }
        spatialGrid = grid
        // Invalidate nearest cache
        cachedNearestCount = -1
    }

    // MARK: - Computed Search & Nearby Lists

    /// Routes matching `debouncedSearchText` (searches route code, origin, and destination in EN/TC).
    public var routeSearchResults: [BusRoute] {
        let query = debouncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return [] }

        let filterKey = selectedOperatorFilter?.rawValue ?? "ALL"
        let cacheKey = "\(query)|\(filterKey)|\(allRoutes.count)"
        if cacheKey == cachedRouteSearchKey {
            return cachedRouteSearchResults
        }

        let pool = selectedOperatorFilter == nil
            ? allRoutes
            : allRoutes.filter { $0.busOperator == selectedOperatorFilter }

        let matches = pool.filter { route in
            route.routeCode.lowercased().contains(query)
                || route.originEN.lowercased().contains(query)
                || route.originTC.lowercased().contains(query)
                || route.destEN.lowercased().contains(query)
                || route.destTC.lowercased().contains(query)
        }

        let sorted = matches.sorted { lhs, rhs in
            let lExact = lhs.routeCode.lowercased() == query
            let rExact = rhs.routeCode.lowercased() == query
            if lExact != rExact { return lExact }
            let lPrefix = lhs.routeCode.lowercased().hasPrefix(query)
            let rPrefix = rhs.routeCode.lowercased().hasPrefix(query)
            if lPrefix != rPrefix { return lPrefix }
            if lhs.busOperator != rhs.busOperator {
                return lhs.busOperator.rawValue < rhs.busOperator.rawValue
            }
            return lhs.routeCode.localizedStandardCompare(rhs.routeCode) == .orderedAscending
        }
        let limited = Array(sorted.prefix(45))
        cachedRouteSearchKey = cacheKey
        cachedRouteSearchResults = limited
        return limited
    }

    /// Stops matching `debouncedSearchText`, ranked by exact/prefix match and proximity to the user or map center.
    public var searchResults: [BusStop] {
        searchStops(near: nil)
    }

    public func searchStops(query explicitQuery: String? = nil, near referenceLocation: CLLocation?) -> [BusStop] {
        let query = (explicitQuery ?? debouncedSearchText).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return [] }

        let anchor = referenceLocation ?? CLLocation(
            latitude: currentRegion.center.latitude,
            longitude: currentRegion.center.longitude
        )

        let filterKey = selectedOperatorFilter?.rawValue ?? "ALL"
        let latBucket = Int((anchor.coordinate.latitude * 200).rounded())
        let lonBucket = Int((anchor.coordinate.longitude * 200).rounded())
        let cacheKey = "\(query)|\(filterKey)|\(allStops.count)|\(latBucket):\(lonBucket)"
        if cacheKey == cachedStopSearchKey {
            return cachedStopSearchResults
        }

        let pool = filteredPool()
        let matches = pool.filter { stop in
            stop.nameEN.lowercased().contains(query) || stop.nameTC.lowercased().contains(query)
        }

        let ranked = matches.sorted { lhs, rhs in
            let lRail = lhs.busOperator.isRailOrWater
            let rRail = rhs.busOperator.isRailOrWater
            let lPrefix = lhs.nameEN.lowercased().hasPrefix(query) || lhs.nameTC.lowercased().hasPrefix(query)
            let rPrefix = rhs.nameEN.lowercased().hasPrefix(query) || rhs.nameTC.lowercased().hasPrefix(query)
            if lPrefix != rPrefix { return lPrefix }
            if lRail != rRail && query.count >= 2 { return lRail }
            return anchor.distance(from: lhs.location) < anchor.distance(from: rhs.location)
        }
        let limited = Array(ranked.prefix(60))
        cachedStopSearchKey = cacheKey
        cachedStopSearchResults = limited
        return limited
    }

    /// Top 25 nearest stops relative to `referenceLocation` using expanding concentric spatial grid rings.
    public func nearestStops(to referenceLocation: CLLocation?) -> [(stop: BusStop, distance: CLLocationDistance)] {
        let anchor = referenceLocation ?? CLLocation(
            latitude: currentRegion.center.latitude,
            longitude: currentRegion.center.longitude
        )
        if let prevAnchor = cachedNearestAnchor,
           cachedNearestCount == allStops.count,
           cachedNearestFilter == selectedOperatorFilter,
           anchor.distance(from: prevAnchor) < 45 {
            return cachedNearestResults
        }

        let centerRow = Int(floor(anchor.coordinate.latitude / spatialCellSize))
        let centerCol = Int(floor(anchor.coordinate.longitude / spatialCellSize))
        let filter = selectedOperatorFilter

        var candidates: [BusStop] = []
        candidates.reserveCapacity(120)

        // Expand ring radius (1 -> 2 -> 4 -> 8 cells, ~550m to ~4.4km) until >= 30 stops found
        for radius in [1, 2, 4, 8] {
            candidates.removeAll(keepingCapacity: true)
            for dr in -radius...radius {
                for dc in -radius...radius {
                    guard let bucket = spatialGrid[gridKey(row: centerRow + dr, col: centerCol + dc)] else { continue }
                    if let filter {
                        candidates.append(contentsOf: bucket.filter { $0.operators.contains(filter) })
                    } else {
                        candidates.append(contentsOf: bucket)
                    }
                }
            }
            if candidates.count >= 30 { break }
        }

        let source = candidates.count >= 10 ? candidates : filteredPool()
        let computed = source
            .map { stop in (stop: stop, distance: anchor.distance(from: stop.location)) }
            .sorted { $0.distance < $1.distance }
            .prefix(25)
            .map { $0 }

        cachedNearestAnchor = anchor
        cachedNearestCount = allStops.count
        cachedNearestFilter = selectedOperatorFilter
        cachedNearestResults = computed
        return computed
    }

    /// Favorite stops resolved in O(|ids|) via `stopsById` fallback to `allStops`.
    public func favoriteStops(matching ids: Set<String>) -> [BusStop] {
        guard !ids.isEmpty else { return [] }
        return allStops
            .filter { ids.contains($0.id) }
            .sorted { $0.localizedName < $1.localizedName }
    }

    /// Resolves full `BusRoute` metadata (fare, service hours, route polyline) for a live `BusETA` row.
    /// Never falls back to an opposite-direction route when multiple variants exist.
    public func routeMetadata(for eta: BusETA) -> BusRoute? {
        let key = "\(eta.busOperator.rawValue):\(eta.route)"
        guard let list = routesByOpAndCode[key], !list.isEmpty else { return nil }

        let normDir: (String) -> String = { raw in
            let up = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if up == "O" || up == "OUTBOUND" { return "O" }
            if up == "I" || up == "INBOUND" { return "I" }
            return up
        }

        // 1. Exact normalized direction match (skip for LRT where ETA dir is platform "P1", not "1"/"2")
        if eta.busOperator != .lrt && !eta.direction.isEmpty {
            let targetDir = normDir(eta.direction)
            if let exactDir = list.first(where: { normDir($0.direction) == targetDir }) {
                return exactDir
            }
        }

        // 2. Destination match in English OR Traditional Chinese
        let destEN = eta.destinationEN.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let destTC = eta.destinationTC.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !destEN.isEmpty || !destTC.isEmpty {
            if let byDest = list.first(where: { route in
                let rEN = route.destEN.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let rTC = route.destTC.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let enHit = !destEN.isEmpty && !rEN.isEmpty && (rEN.contains(destEN) || destEN.contains(rEN))
                let tcHit = !destTC.isEmpty && !rTC.isEmpty && (rTC.contains(destTC) || destTC.contains(rTC))
                return enHit || tcHit
            }) {
                return byDest
            }
        }

        // 3. Only return the sole variant when unambiguous; never guess wrong direction on multi-variant routes
        return list.count == 1 ? list.first : nil
    }

    // MARK: - Stop Loading & Cache

    public func loadStops(forceRefresh: Bool = false) async {
        isLoadingStops = true
        stopLoadError = nil
        allStops = mtrStations + lrtStations + tramStops + ferryStops
        rebuildSpatialGrid()
        rebuildRoutesIndex()
        updateVisibleStops(for: currentRegion)

        // 1. Load local cache / bundled V2 seed immediately (0ms offline-first)
        if !forceRefresh {
            for op in [BusOperator.kmb, .citybus, .gmb, .nlb] {
                if let cached = await cacheService.loadStops(for: op) {
                    assignStops(cached.stops, for: op)
                    if op == .gmb, let meta = await cacheService.loadGMBRouteMeta() {
                        await apiService.setGMBRouteMeta(meta)
                    }
                }
            }
            if let nlbMeta = await cacheService.loadNLBMetadata() {
                nlbRoutes = nlbMeta.bundle.routes
                nlbRouteStopsGraph = nlbMeta.bundle.routeStopsGraph
                await apiService.setNLBMetadata(routes: nlbMeta.bundle.routes, stopRouteIds: nlbMeta.bundle.stopRouteIds)
            }
            let indexMeta = await cacheService.loadStopRoutesIndexWithMeta()
            stopRoutesIndex = indexMeta.index
            let graphMeta = await cacheService.loadRouteStopsGraphWithMeta()
            baseRouteStopsGraph = graphMeta.graph
            routeStopsGraph = mergeAllRouteGraphs(base: baseRouteStopsGraph)
            if let cachedRoutes = await cacheService.loadRoutes() {
                busRoutes = cachedRoutes.routes
                rebuildRoutesIndex()
            }
            lastTransitDatabaseRefresh = await cacheService.lastDatabaseRefreshDate()
        }

        if !kmbStops.isEmpty || !citybusStops.isEmpty {
            isLoadingStops = false
        }

        // 2. Refresh any stale (>7d) caches silently in the background
        async let kmbLoad: Void = loadOperatorStops(.kmb, forceRefresh: forceRefresh)
        async let ctbLoad: Void = loadOperatorStops(.citybus, forceRefresh: forceRefresh)
        async let gmbLoad: Void = loadOperatorStops(.gmb, forceRefresh: forceRefresh)
        async let nlbLoad: Void = loadOperatorStops(.nlb, forceRefresh: forceRefresh)
        async let routesLoad: Void = loadBusRoutes(forceRefresh: forceRefresh)
        _ = await (kmbLoad, ctbLoad, gmbLoad, nlbLoad, routesLoad)

        lastTransitDatabaseRefresh = await cacheService.lastDatabaseRefreshDate() ?? Date()
        isLoadingStops = false

        if !forceRefresh {
            await scheduleWeeklyHeavyCrawlIfNeeded()
        }
    }

    /// Manually refreshes ALL transit operators (including CTB/GMB stops, routes, graph, and stop-route index).
    public func refreshFullTransitDatabase() async {
        guard !isRefreshingTransitDatabase else { return }
        isRefreshingTransitDatabase = true
        defer { isRefreshingTransitDatabase = false }
        await loadStops(forceRefresh: true)
        SharedWidgetStore.sharedDefaults.set(Date(), forKey: lastHeavyCrawlDefaultsKey)
        lastTransitDatabaseRefresh = await cacheService.lastDatabaseRefreshDate() ?? Date()
    }

    private func scheduleWeeklyHeavyCrawlIfNeeded() async {
        guard weeklyCrawlTask == nil else { return }
        guard NetworkMonitor.shared.isConnected && !NetworkMonitor.shared.isExpensive else { return }

        let defaults = SharedWidgetStore.sharedDefaults
        if let lastDate = defaults.object(forKey: lastHeavyCrawlDefaultsKey) as? Date,
           Date().timeIntervalSince(lastDate) < 7 * 86_400 {
            return
        }

        let ctbFresh = await cacheService.loadStops(for: .citybus)?.isFresh ?? false
        let gmbFresh = await cacheService.loadStops(for: .gmb)?.isFresh ?? false
        guard !ctbFresh || !gmbFresh else { return }

        weeklyCrawlTask = Task(priority: .utility) { [weak self] in
            defer {
                Task { @MainActor in self?.weeklyCrawlTask = nil }
            }
            guard let self else { return }
            // Wait a few seconds so app launch remains snappy
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, NetworkMonitor.shared.isConnected, !NetworkMonitor.shared.isExpensive else { return }
            if !ctbFresh {
                await self.loadOperatorStops(.citybus, forceRefresh: true)
            }
            if !Task.isCancelled && !gmbFresh && NetworkMonitor.shared.isConnected && !NetworkMonitor.shared.isExpensive {
                await self.loadOperatorStops(.gmb, forceRefresh: true)
            }
            if !Task.isCancelled {
                SharedWidgetStore.sharedDefaults.set(Date(), forKey: self.lastHeavyCrawlDefaultsKey)
                self.lastTransitDatabaseRefresh = await self.cacheService.lastDatabaseRefreshDate() ?? Date()
            }
        }
    }

    private func mergeGraphSlice(_ slice: [String: [String]], prefix: String) async {
        guard !slice.isEmpty else { return }
        let existingCount = baseRouteStopsGraph.keys.filter { $0.hasPrefix(prefix) }.count
        if existingCount > 50 && slice.count < Int(Double(existingCount) * 0.70) {
            return
        }
        var updated = baseRouteStopsGraph.filter { !$0.key.hasPrefix(prefix) }
        for (k, v) in slice {
            updated[k] = v
        }
        baseRouteStopsGraph = updated
        routeStopsGraph = mergeAllRouteGraphs(base: baseRouteStopsGraph)
        await cacheService.saveRouteStopsGraph(baseRouteStopsGraph)
    }

    private func mergeStopIndexSlice(_ slice: [String: [String]], prefix: String) async {
        guard !slice.isEmpty else { return }
        let existingCount = stopRoutesIndex.keys.filter { $0.hasPrefix(prefix) }.count
        if existingCount > 100 && slice.count < Int(Double(existingCount) * 0.70) {
            return
        }
        var updated = stopRoutesIndex.filter { !$0.key.hasPrefix(prefix) }
        for (k, v) in slice {
            updated[k] = v
        }
        stopRoutesIndex = updated
        await cacheService.saveStopRoutesIndex(stopRoutesIndex)
    }

    private func mergeAllRouteGraphs(base: [String: [String]]) -> [String: [String]] {
        var merged = base
        for (k, v) in TramDirectory.routeStopsGraph { merged[k] = v }
        for (k, v) in FerryDirectory.routeStopsGraph { merged[k] = v }
        for (k, v) in nlbRouteStopsGraph { merged[k] = v }
        return merged
    }

    private func loadBusRoutes(forceRefresh: Bool) async {
        let indexMeta = await cacheService.loadStopRoutesIndexWithMeta()
        stopRoutesIndex = indexMeta.index
        let graphMeta = await cacheService.loadRouteStopsGraphWithMeta()
        baseRouteStopsGraph = graphMeta.graph
        routeStopsGraph = mergeAllRouteGraphs(base: baseRouteStopsGraph)

        // Single-request KMB graph + stop-route index refresh whenever forced or stale
        if forceRefresh || !graphMeta.isFresh || !indexMeta.isFresh {
            if let kmbGraph = await apiService.fetchKMBRouteStopsGraph() {
                await mergeGraphSlice(kmbGraph.graph, prefix: "KMB:")
                await mergeStopIndexSlice(kmbGraph.stopIndex, prefix: "KMB:")
            }
        }

        if !forceRefresh, let cached = await cacheService.loadRoutes() {
            busRoutes = cached.routes
            rebuildRoutesIndex()
            if cached.isFresh { return }
        }

        let previousById = Dictionary(busRoutes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let preservedNonKMBCTB = busRoutes.filter { $0.busOperator != .kmb && $0.busOperator != .citybus }
        let freshKMBCTB = await apiService.fetchBusRoutesWithSchedules()
        if !freshKMBCTB.isEmpty {
            // Preserve bundled Octopus fares across schedule refreshes
            let mergedFresh = freshKMBCTB.map { route -> BusRoute in
                var copy = route
                if copy.fullFareHKD == nil {
                    copy.fullFareHKD = previousById[route.id]?.fullFareHKD
                }
                return copy
            }
            busRoutes = mergedFresh + preservedNonKMBCTB
            rebuildRoutesIndex()
            await cacheService.saveRoutes(busRoutes)
        }
    }

    private func rebuildRoutesIndex() {
        var seen = Set<String>()
        var combined: [BusRoute] = []
        let staticRoutes = TramDirectory.routes + FerryDirectory.routes
        combined.reserveCapacity(busRoutes.count + gmbRoutes.count + nlbRoutes.count + staticRoutes.count)

        for r in busRoutes + gmbRoutes + nlbRoutes + staticRoutes where seen.insert(r.id).inserted {
            combined.append(r)
        }
        allRoutes = combined
        routesById = Dictionary(combined.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var byOpCode: [String: [BusRoute]] = [:]
        for r in combined {
            byOpCode["\(r.busOperator.rawValue):\(r.routeCode)", default: []].append(r)
        }
        routesByOpAndCode = byOpCode
    }

    private func loadOperatorStops(_ op: BusOperator, forceRefresh: Bool) async {
        if op.isRailOrWater { return }
        if !forceRefresh, let cached = await cacheService.loadStops(for: op) {
            assignStops(cached.stops, for: op)
            if op == .gmb, let meta = await cacheService.loadGMBRouteMeta() {
                await apiService.setGMBRouteMeta(meta)
            }
            if op == .nlb, let nlbMeta = await cacheService.loadNLBMetadata(), nlbMeta.isFresh {
                nlbRoutes = nlbMeta.bundle.routes
                nlbRouteStopsGraph = nlbMeta.bundle.routeStopsGraph
                routeStopsGraph = mergeAllRouteGraphs(base: routeStopsGraph)
                rebuildRoutesIndex()
                await apiService.setNLBMetadata(routes: nlbMeta.bundle.routes, stopRouteIds: nlbMeta.bundle.stopRouteIds)
                return
            }
            if cached.isFresh && op != .nlb {
                return
            }
            // Avoid bulk >6,000-request CTB/GMB crawls on startup — only run them on explicit forceRefresh!
            if op == .citybus || op == .gmb {
                return
            }
        }

        do {
            let fresh: [BusStop]
            switch op {
            case .kmb:
                fresh = try await apiService.fetchKMBStops()
            case .citybus:
                let ctbData = try await apiService.fetchCitybusNetworkData()
                fresh = ctbData.stops
                if fresh.count >= Int(Double(max(0, citybusStops.count)) * 0.70) || citybusStops.count <= 100 {
                    await mergeGraphSlice(ctbData.graph, prefix: "CTB:")
                    await mergeStopIndexSlice(ctbData.stopIndex, prefix: "CTB:")
                }
            case .gmb:
                let result = try await apiService.fetchGMBStopsAndRoutes()
                if result.stops.count < 1000 && !gmbStops.isEmpty {
                    return
                }
                fresh = result.stops
                gmbRoutes = result.routes
                let nonGMBRoutes = busRoutes.filter { $0.busOperator != .gmb }
                if !result.routes.isEmpty {
                    busRoutes = nonGMBRoutes + result.routes
                    await cacheService.saveRoutes(busRoutes)
                }
                rebuildRoutesIndex()
                await cacheService.saveGMBRouteMeta(result.meta)
                await mergeGraphSlice(result.graph, prefix: "GMB:")
                await mergeStopIndexSlice(result.stopIndex, prefix: "GMB:")
            case .nlb:
                let result = try await apiService.fetchNLBStopsAndRoutes()
                fresh = result.stops
                nlbRoutes = result.routes
                nlbRouteStopsGraph = result.routeStopsGraph
                for (k, v) in result.routeStopsGraph {
                    routeStopsGraph[k] = v
                }
                rebuildRoutesIndex()
                await cacheService.saveNLBMetadata(
                    StopCacheService.NLBMetadataBundle(
                        routes: result.routes,
                        routeStopsGraph: result.routeStopsGraph,
                        stopRouteIds: result.stopRouteIds
                    )
                )
            case .mtr, .lrt, .tram, .ferry:
                return
            }
            if !fresh.isEmpty {
                let existingCount: Int
                switch op {
                case .kmb: existingCount = kmbStops.count
                case .citybus: existingCount = citybusStops.count
                case .gmb: existingCount = gmbStops.count
                case .nlb: existingCount = nlbStops.count
                case .mtr, .lrt, .tram, .ferry: existingCount = 0
                }
                // Never overwrite a healthy cached stop dataset with a partial network response (<70%)!
                if existingCount > 100 && fresh.count < Int(Double(existingCount) * 0.70) {
                    return
                }
                assignStops(fresh, for: op)
                await cacheService.saveStops(fresh, for: op)
            }
        } catch {
            let existing: [BusStop]
            switch op {
            case .kmb: existing = kmbStops
            case .citybus: existing = citybusStops
            case .gmb: existing = gmbStops
            case .nlb: existing = nlbStops
            case .mtr, .lrt, .tram, .ferry: existing = []
            }
            if existing.isEmpty && op != .nlb {
                stopLoadError = error.localizedDescription
            }
        }
    }

    private func assignStops(_ stops: [BusStop], for op: BusOperator) {
        switch op {
        case .kmb:
            kmbStops = stops
        case .citybus:
            citybusStops = stops
        case .gmb:
            gmbStops = stops
        case .nlb:
            nlbStops = stops
        case .mtr, .lrt, .tram, .ferry:
            break
        }
        let mergedBusStops = Self.mergeSharedBusStops(kmb: kmbStops, citybus: citybusStops)
        allStops = mtrStations + lrtStations + tramStops + ferryStops + mergedBusStops + gmbStops + nlbStops

        var map: [String: BusStop] = [:]
        map.reserveCapacity(allStops.count + 2500)
        for stop in allStops {
            map[stop.id] = stop
            for member in stop.members {
                map["\(member.busOperator.rawValue):\(member.stopId)"] = stop
            }
        }
        stopsById = map
        rebuildSpatialGrid()
        updateVisibleStops(for: currentRegion)
    }

    /// Merges KMB and Citybus stops within 35 meters into a single combined `BusStop`,
    /// keeping single-operator stops untouched.
    private static func mergeSharedBusStops(kmb: [BusStop], citybus: [BusStop]) -> [BusStop] {
        guard !kmb.isEmpty, !citybus.isEmpty else {
            return kmb + citybus
        }

        let cellSize = 0.001 // ~111m latitude grid
        var ctbGrid: [String: [Int]] = [:]
        ctbGrid.reserveCapacity(citybus.count)
        for (idx, stop) in citybus.enumerated() {
            let r = Int(floor(stop.latitude / cellSize))
            let c = Int(floor(stop.longitude / cellSize))
            ctbGrid["\(r):\(c)", default: []].append(idx)
        }

        var usedCTBIndices = Set<Int>()
        var result: [BusStop] = []
        result.reserveCapacity(kmb.count + citybus.count)

        let mergeRadiusMeters: CLLocationDistance = 35.0

        for kmbStop in kmb {
            let r = Int(floor(kmbStop.latitude / cellSize))
            let c = Int(floor(kmbStop.longitude / cellSize))
            let kmbLoc = kmbStop.location

            var bestIdx: Int?
            var bestDist = mergeRadiusMeters

            for dr in -1...1 {
                for dc in -1...1 {
                    guard let candidates = ctbGrid["\(r + dr):\(c + dc)"] else { continue }
                    for idx in candidates where !usedCTBIndices.contains(idx) {
                        let d = kmbLoc.distance(from: citybus[idx].location)
                        if d < bestDist {
                            bestDist = d
                            bestIdx = idx
                        }
                    }
                }
            }

            if let matchIdx = bestIdx {
                usedCTBIndices.insert(matchIdx)
                let ctbStop = citybus[matchIdx]
                let merged = BusStop(
                    stopId: kmbStop.stopId,
                    busOperator: .kmb,
                    nameEN: kmbStop.nameEN.isEmpty ? ctbStop.nameEN : kmbStop.nameEN,
                    nameTC: kmbStop.nameTC.isEmpty ? ctbStop.nameTC : kmbStop.nameTC,
                    latitude: (kmbStop.latitude + ctbStop.latitude) / 2.0,
                    longitude: (kmbStop.longitude + ctbStop.longitude) / 2.0,
                    members: [
                        BusStopMember(stopId: kmbStop.stopId, busOperator: .kmb),
                        BusStopMember(stopId: ctbStop.stopId, busOperator: .citybus)
                    ]
                )
                result.append(merged)
            } else {
                result.append(kmbStop)
            }
        }

        for (idx, ctbStop) in citybus.enumerated() where !usedCTBIndices.contains(idx) {
            result.append(ctbStop)
        }

        return result
    }

    // MARK: - Route Selection

    public func selectRoute(_ route: BusRoute) {
        selectedRoute = route
        routeStopETAs = [:]
        roadSnapTask?.cancel()

        let localStops: [BusStop] = (routeStopsGraph[route.id] ?? []).compactMap { stopsById[$0] }
        if !localStops.isEmpty {
            selectedRouteStops = localStops
            selectedRoutePolyline = localStops.map { RoutePoint(coordinate: $0.coordinate) }
            isLoadingRouteStops = false
            isLoadingRouteETAs = true
            startRoadSnap(for: route, stops: localStops)
            Task { [weak self] in
                guard let self else { return }
                let etas = await self.apiService.fetchNextETAsAlongRoute(for: route, stops: localStops)
                guard self.selectedRoute?.id == route.id else { return }
                self.routeStopETAs = etas
                self.isLoadingRouteETAs = false
            }
            return
        }

        selectedRouteStops = []
        selectedRoutePolyline = []
        isLoadingRouteStops = true
        isLoadingRouteETAs = true
        Task { [weak self] in
            guard let self else { return }
            let stops = await self.apiService.fetchRouteStops(for: route, allStopsByCompositeId: self.stopsById)
            guard self.selectedRoute?.id == route.id else { return }
            self.selectedRouteStops = stops
            self.selectedRoutePolyline = stops.map { RoutePoint(coordinate: $0.coordinate) }
            self.isLoadingRouteStops = false
            self.startRoadSnap(for: route, stops: stops)

            let etas = await self.apiService.fetchNextETAsAlongRoute(for: route, stops: stops)
            guard self.selectedRoute?.id == route.id else { return }
            self.routeStopETAs = etas
            self.isLoadingRouteETAs = false
        }
    }

    private func startRoadSnap(for route: BusRoute, stops: [BusStop]) {
        guard !route.busOperator.isRailOrWater, stops.count >= 2 else { return }
        roadSnapTask?.cancel()
        roadSnapTask = Task { [weak self] in
            let snapped = await RouteGeometryService.shared.snapRoadPolyline(
                routeKey: route.id,
                stops: stops,
                busOperator: route.busOperator
            )
            guard !Task.isCancelled, let self, self.selectedRoute?.id == route.id else { return }
            if snapped.count >= 2 {
                self.selectedRoutePolyline = snapped
            }
        }
    }

    public func clearSelectedRoute() {
        roadSnapTask?.cancel()
        roadSnapTask = nil
        selectedRoute = nil
        selectedRouteStops = []
        selectedRoutePolyline = []
        routeStopETAs = [:]
        isLoadingRouteStops = false
        isLoadingRouteETAs = false
    }

    public func closestRouteStop(to referenceLocation: CLLocation?) -> (stop: BusStop, distance: CLLocationDistance, index: Int)? {
        guard !selectedRouteStops.isEmpty else { return nil }
        let anchor = referenceLocation ?? CLLocation(
            latitude: currentRegion.center.latitude,
            longitude: currentRegion.center.longitude
        )
        var best: (stop: BusStop, distance: CLLocationDistance, index: Int)?
        for (idx, stop) in selectedRouteStops.enumerated() {
            let dist = anchor.distance(from: stop.location)
            if best == nil || dist < best!.distance {
                best = (stop, dist, idx)
            }
        }
        return best
    }

    public func oppositeRoute(for route: BusRoute) -> BusRoute? {
        allRoutes.first {
            $0.busOperator == route.busOperator
                && $0.routeCode == route.routeCode
                && $0.direction != route.direction
        }
    }

    public func flipSelectedRouteDirection() {
        guard let current = selectedRoute, let opposite = oppositeRoute(for: current) else { return }
        selectRoute(opposite)
    }

    // MARK: - Debounced O(k) Spatial Grid MapKit Viewport Filtering

    public func onRegionChanged(_ newRegion: MKCoordinateRegion) {
        currentRegion = newRegion
        regionDebounceTask?.cancel()
        regionDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled, let self else { return }
            self.updateVisibleStops(for: newRegion)
        }
    }

    public func applyOperatorFilter(_ filter: BusOperator?) {
        selectedOperatorFilter = filter
        updateVisibleStops(for: currentRegion)
    }

    /// Queries only spatial grid cells overlapping the current viewport (unless zoomed out across all HK),
    /// prioritizing MTR/LRT rail stations during grid thinning so major rail hubs stay visible at every zoom level.
    public func updateVisibleStops(for region: MKCoordinateRegion) {
        let latPadding = region.span.latitudeDelta * 0.15
        let lonPadding = region.span.longitudeDelta * 0.15

        let minLat = region.center.latitude - (region.span.latitudeDelta / 2.0) - latPadding
        let maxLat = region.center.latitude + (region.span.latitudeDelta / 2.0) + latPadding
        let minLon = region.center.longitude - (region.span.longitudeDelta / 2.0) - lonPadding
        let maxLon = region.center.longitude + (region.span.longitudeDelta / 2.0) + lonPadding

        let minRow = Int(floor(minLat / spatialCellSize))
        let maxRow = Int(floor(maxLat / spatialCellSize))
        let minCol = Int(floor(minLon / spatialCellSize))
        let maxCol = Int(floor(maxLon / spatialCellSize))
        let cellCount = max(0, (maxRow - minRow + 1)) * max(0, (maxCol - minCol + 1))

        let filter = selectedOperatorFilter
        var inBounds: [BusStop] = []

        if cellCount <= 2500 && !spatialGrid.isEmpty {
            inBounds.reserveCapacity(min(allStops.count, cellCount * 12))
            for r in minRow...maxRow {
                for c in minCol...maxCol {
                    guard let bucket = spatialGrid[gridKey(row: r, col: c)] else { continue }
                    for stop in bucket {
                        if let filter, !stop.operators.contains(filter) { continue }
                        if stop.latitude >= minLat && stop.latitude <= maxLat &&
                           stop.longitude >= minLon && stop.longitude <= maxLon {
                            inBounds.append(stop)
                        }
                    }
                }
            }
        } else {
            inBounds = filteredPool().filter { stop in
                stop.latitude >= minLat && stop.latitude <= maxLat &&
                stop.longitude >= minLon && stop.longitude <= maxLon
            }
        }

        // Zoomed-out clustering: group dense stops into sleek count badges when span > 0.015°
        if region.span.latitudeDelta > 0.015 && selectedRoute == nil {
            let result = MapStopCluster.cluster(stops: inBounds, region: region, gridDivisions: 10.0)
            var singles = result.singles
            if let selected = selectedStop, !singles.contains(where: { $0.id == selected.id }) {
                singles.append(selected)
            }
            visibleClusters = result.clusters
            visibleStops = Array(singles.prefix(maxVisibleAnnotations))
            isClusteredView = !result.clusters.isEmpty
            return
        }

        visibleClusters = []
        isClusteredView = false

        if inBounds.count <= maxVisibleAnnotations {
            visibleStops = inBounds
        } else {
            let gridDimension = 16.0
            let latStep = max((maxLat - minLat) / gridDimension, 0.0001)
            let lonStep = max((maxLon - minLon) / gridDimension, 0.0001)

            // Prioritize rail & ferry hubs first so major interchanges remain anchored when zoomed out
            let prioritized = inBounds.sorted { lhs, rhs in
                let lRail = lhs.busOperator.isRailOrWater
                let rRail = rhs.busOperator.isRailOrWater
                return lRail && !rRail
            }

            var seenCells = Set<Int64>()
            var sampled: [BusStop] = []
            sampled.reserveCapacity(maxVisibleAnnotations)

            for stop in prioritized {
                let row = Int((stop.latitude - minLat) / latStep)
                let col = Int((stop.longitude - minLon) / lonStep)
                if seenCells.insert(gridKey(row: row, col: col)).inserted {
                    sampled.append(stop)
                    if sampled.count >= maxVisibleAnnotations { break }
                }
            }

            if let selected = selectedStop, !sampled.contains(where: { $0.id == selected.id }) {
                sampled.append(selected)
            }
            visibleStops = sampled
        }
    }

    private func filteredPool() -> [BusStop] {
        guard let filter = selectedOperatorFilter else {
            return allStops
        }
        return allStops.filter { $0.operators.contains(filter) }
    }

    // MARK: - Stop Selection & 30s Auto-Refresh ETAs

    public func selectStop(_ stop: BusStop) {
        selectedStop = stop
        etas = []
        etaError = nil
        startETAPolling(for: stop)
    }

    public func clearSelection() {
        etaRefreshTask?.cancel()
        etaRefreshTask = nil
        selectedStop = nil
        etas = []
        etaError = nil
    }

    public func refreshCurrentStopETAs() async {
        guard let stop = selectedStop else { return }
        await fetchETAs(for: stop)
    }

    private func startETAPolling(for stop: BusStop) {
        etaRefreshTask?.cancel()
        etaRefreshTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.fetchETAs(for: stop)
                try? await Task.sleep(nanoseconds: self.etaRefreshIntervalSeconds * 1_000_000_000)
            }
        }
    }

    public func resolveStop(byId id: String) -> BusStop? {
        stopsById[id] ?? allStops.first { $0.id == id || $0.stopId == id }
    }

    private func fetchETAs(for stop: BusStop) async {
        isLoadingETAs = true
        defer { isLoadingETAs = false }
        etaError = nil
        do {
            let fetched = try await apiService.fetchETAs(for: stop)
            guard !Task.isCancelled, selectedStop?.id == stop.id else { return }
            etas = mergeMissingServingRoutes(for: stop, liveETAs: fetched)
            lastETARefresh = Date()
            // Only refresh widget snapshot if this stop is saved as a Favorite (avoid clobbering user's pinned routes!)
            let snap = SharedWidgetStore.shared.loadSnapshot()
            if snap.favoriteStops.first?.id == stop.id {
                syncWidgetETAs(for: stop, etas: fetched)
            }
        } catch {
            guard !Task.isCancelled, selectedStop?.id == stop.id else { return }
            let fallback = mergeMissingServingRoutes(for: stop, liveETAs: [])
            if fallback.isEmpty {
                etaError = error.localizedDescription
            } else {
                etas = fallback
            }
        }
    }

    /// Refreshes the shared widget snapshot with live ETAs for the user's top favorite stop,
    /// independent of whichever stop is currently open in the inspector.
    public func refreshWidgetFavoriteETAs(favoriteIDs: Set<String>) async {
        let favs = favoriteStops(matching: favoriteIDs)
        SharedWidgetStore.shared.updateFavoriteStops(favs)
        guard let primary = favs.first,
              let fetched = try? await apiService.fetchETAs(for: primary),
              !fetched.isEmpty else {
            return
        }
        syncWidgetETAs(for: primary, etas: fetched)
    }

    private func syncWidgetETAs(for stop: BusStop, etas: [BusETA]) {
        let grouped = BusETAMerger.mergeGroups(from: etas)
        let upcoming = grouped.compactMap { group -> WidgetPinnedETA? in
            guard let firstDate = group.firstETA.etaDate else { return nil }
            let backups = group.subsequentETAs.compactMap(\.etaDate).prefix(2).map { $0 }
            return WidgetPinnedETA(
                id: group.id,
                busOperator: group.firstETA.busOperator,
                route: group.route,
                destinationEN: group.destinationEN,
                destinationTC: group.destinationTC,
                etaDate: firstDate,
                secondaryETADates: backups,
                stopId: stop.stopId,
                stopNameEN: stop.nameEN,
                stopNameTC: stop.nameTC,
                remarks: group.firstETA.localizedRemarks
            )
        }
        if !upcoming.isEmpty {
            SharedWidgetStore.shared.updatePinnedETAs(Array(upcoming.prefix(6)))
        }
    }

    /// Ensures every route known to serve `stop` appears in the sheet even if it currently has no live ETA.
    private func mergeMissingServingRoutes(for stop: BusStop, liveETAs: [BusETA]) -> [BusETA] {
        var presentKeys = Set(liveETAs.map { "\($0.busOperator.rawValue):\($0.route)" })
        var combined = liveETAs

        for member in stop.members {
            let memberKey = "\(member.busOperator.rawValue):\(member.stopId)"
            let routeIds = stopRoutesIndex[memberKey] ?? []
            for rid in routeIds {
                guard let route = routesById[rid] else { continue }
                let opRouteKey = "\(route.busOperator.rawValue):\(route.routeCode)"
                if presentKeys.insert(opRouteKey).inserted {
                    let remarksEN = route.formattedServiceHours ?? "No upcoming departure"
                    let remarksTC = route.formattedServiceHours ?? "暫無即將開出班次"
                    combined.append(
                        BusETA(
                            id: "STATIC:\(memberKey):\(route.id)",
                            busOperator: route.busOperator,
                            route: route.routeCode,
                            direction: route.direction,
                            destinationEN: route.destEN,
                            destinationTC: route.destTC,
                            etaDate: nil,
                            remarksEN: remarksEN,
                            remarksTC: remarksTC,
                            etaSequence: 999
                        )
                    )
                }
            }
        }
        return combined
    }
}
