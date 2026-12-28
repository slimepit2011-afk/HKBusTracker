import Foundation

/// On-disk JSON cache for bus stops with a 24-hour refresh policy.
public actor StopCacheService {
    public static let shared = StopCacheService()

    private struct CachedStopPayload: Codable {
        let cachedAt: Date
        let stops: [BusStop]
    }

    private let cacheDirectory: URL
    private let ttl: TimeInterval

    /// - Parameters:
    ///   - cacheDirectory: Directory where JSON cache files are stored. Defaults to the user's Caches directory.
    ///   - ttl: Cache freshness duration in seconds. Defaults to 7 days (604,800s).
    public init(cacheDirectory: URL? = nil, ttl: TimeInterval = 7 * 86_400) {
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedWidgetStore.appGroupIdentifier) {
            self.cacheDirectory = groupURL
                .appendingPathComponent("Library/Caches", isDirectory: true)
                .appendingPathComponent("HKBusTrackerCacheV2", isDirectory: true)
        } else {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.cacheDirectory = base.appendingPathComponent("HKBusTrackerCacheV2", isDirectory: true)
        }
        self.ttl = ttl
    }

    private func fileURL(for busOperator: BusOperator) -> URL {
        cacheDirectory.appendingPathComponent("stops_\(busOperator.rawValue.lowercased()).json")
    }

    /// Loads cached stops for an operator if present, along with whether the cache is still fresh.
    /// Falls back to bundled seed data for KMB, Citybus, and GMB if no local cache exists yet.
    public func loadStops(for busOperator: BusOperator) -> (stops: [BusStop], isFresh: Bool)? {
        let url = fileURL(for: busOperator)
        if let data = try? Data(contentsOf: url),
           let payload = try? JSONDecoder().decode(CachedStopPayload.self, from: data),
           !payload.stops.isEmpty {
            let age = Date().timeIntervalSince(payload.cachedAt)
            return (payload.stops, age < ttl)
        }

        let seedName: String?
        switch busOperator {
        case .kmb: seedName = "stops_kmb"
        case .citybus: seedName = "stops_ctb"
        case .gmb: seedName = "stops_gmb"
        case .nlb, .mtr, .lrt, .tram, .ferry: seedName = nil
        }

        if let seedName,
           let seedURL = Bundle.module.url(forResource: seedName, withExtension: "json"),
           let data = try? Data(contentsOf: seedURL),
           let payload = try? JSONDecoder().decode(CachedStopPayload.self, from: data),
           !payload.stops.isEmpty {
            let age = Date().timeIntervalSince(payload.cachedAt)
            return (payload.stops, age < ttl)
        }

        return nil
    }

    /// Atomically persists stops for an operator with the current timestamp.
    public func saveStops(_ stops: [BusStop], for busOperator: BusOperator) {
        guard !stops.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            let payload = CachedStopPayload(cachedAt: Date(), stops: stops)
            let data = try JSONEncoder().encode(payload)
            try data.write(to: fileURL(for: busOperator), options: .atomic)
        } catch {
            // Non-fatal: app continues working with in-memory stops.
        }
    }

    // MARK: - Route & GMB Metadata Cache

    private struct CachedRoutesPayload: Codable {
        let cachedAt: Date
        let routes: [BusRoute]
    }

    public func loadRoutes() -> (routes: [BusRoute], isFresh: Bool)? {
        let url = cacheDirectory.appendingPathComponent("routes_all.json")
        if let data = try? Data(contentsOf: url),
           let payload = try? JSONDecoder().decode(CachedRoutesPayload.self, from: data),
           !payload.routes.isEmpty {
            return (payload.routes, Date().timeIntervalSince(payload.cachedAt) < ttl)
        }
        if let seedURL = Bundle.module.url(forResource: "routes_all", withExtension: "json"),
           let data = try? Data(contentsOf: seedURL),
           let payload = try? JSONDecoder().decode(CachedRoutesPayload.self, from: data),
           !payload.routes.isEmpty {
            return (payload.routes, Date().timeIntervalSince(payload.cachedAt) < ttl)
        }
        return nil
    }

    public func saveRoutes(_ routes: [BusRoute]) {
        guard !routes.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            let payload = CachedRoutesPayload(cachedAt: Date(), routes: routes)
            let data = try JSONEncoder().encode(payload)
            try data.write(to: cacheDirectory.appendingPathComponent("routes_all.json"), options: .atomic)
        } catch {}
    }

    public func loadGMBRouteMeta() -> [String: GMBRouteMeta]? {
        let url = cacheDirectory.appendingPathComponent("gmb_route_meta.json")
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([String: GMBRouteMeta].self, from: data) {
            return decoded
        }
        if let seedURL = Bundle.module.url(forResource: "gmb_route_meta", withExtension: "json"),
           let data = try? Data(contentsOf: seedURL),
           let decoded = try? JSONDecoder().decode([String: GMBRouteMeta].self, from: data) {
            return decoded
        }
        return nil
    }

    public func saveGMBRouteMeta(_ meta: [String: GMBRouteMeta]) {
        guard !meta.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(meta)
            try data.write(to: cacheDirectory.appendingPathComponent("gmb_route_meta.json"), options: .atomic)
        } catch {}
    }

    public struct NLBMetadataBundle: Codable, Sendable {
        public let cachedAt: Date
        public let routes: [BusRoute]
        public let routeStopsGraph: [String: [String]]
        public let stopRouteIds: [String: [String]]

        public init(cachedAt: Date = Date(), routes: [BusRoute], routeStopsGraph: [String: [String]], stopRouteIds: [String: [String]]) {
            self.cachedAt = cachedAt
            self.routes = routes
            self.routeStopsGraph = routeStopsGraph
            self.stopRouteIds = stopRouteIds
        }
    }

    public func loadNLBMetadata() -> (bundle: NLBMetadataBundle, isFresh: Bool)? {
        let url = cacheDirectory.appendingPathComponent("nlb_meta.json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(NLBMetadataBundle.self, from: data),
              !decoded.routes.isEmpty else {
            return nil
        }
        return (decoded, Date().timeIntervalSince(decoded.cachedAt) < ttl)
    }

    public func saveNLBMetadata(_ bundle: NLBMetadataBundle) {
        guard !bundle.routes.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(bundle)
            try data.write(to: cacheDirectory.appendingPathComponent("nlb_meta.json"), options: .atomic)
        } catch {}
    }

    /// Loads the bundled `[ "<OP>:<stopId>": ["<routeId>"] ]` index so stops always list all serving routes
    /// even when a route currently has no live ETA.
    public func loadStopRoutesIndex() -> [String: [String]] {
        guard let seedURL = Bundle.module.url(forResource: "stop_routes_index", withExtension: "json"),
              let data = try? Data(contentsOf: seedURL),
              let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    /// Loads the bundled ordered route-to-stop sequence graph for multi-leg RAPTOR trip planning.
    public func loadRouteStopsGraph() -> [String: [String]] {
        guard let seedURL = Bundle.module.url(forResource: "route_stops_graph", withExtension: "json"),
              let data = try? Data(contentsOf: seedURL),
              let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) else {
            return [:]
        }
        return decoded
    }
}
