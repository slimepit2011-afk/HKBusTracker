import CoreLocation
import Foundation
import MapKit

/// Intelligent 4-round RAPTOR multi-leg Hong Kong transit planner supporting 0–4 legs across all 5 HK modes
/// (`KMB`, `Citybus`, `Minibus / 小巴`, `MTR`, and `Light Rail / 輕鐵`).
///
/// Commuter Intelligence Engine ("Think Like a Local"):
/// 1. **Distance + Dwell Physics**: Combines stop dwell times with actual segment path distance & mode speeds
///    (MTR 55 km/h traffic-proof, Highway/Tunnel Express Bus 41 km/h, Light Rail 28 km/h, GMB 26 km/h, Urban Bus 22 km/h).
/// 2. **Mode-Aware Transfer Friction**: Paid-area MTR cross-platform interchanges cost ~2.5m wait + low friction,
///    same-stop Bus-Bus Interchanges (BBI) cost moderate friction, and cross-street multi-fare bus transfers carry realistic friction.
/// 3. **Anti-Micro-Hop & Progress Guards**: Rejects boarding a 2nd/3rd bus for 1 tiny stop (< 650m) or alighting further from the destination than the previous stop, and blocks circular-route loops & wild geographic detours.
/// 4. **Active Service-Window Awareness**: Filters out overnight `N*`/`NA*` routes in daytime and checks `firstBusTime...lastBusTime` windows against current Hong Kong time so peak-only routes aren't suggested off-hours.
/// 5. **Post-Verification Pareto Dominance Pruning & Reasoning**: Fact-checks real `MKDirections` street footpaths & chained live ETAs, prunes dominated/outlier routes, and tags each surviving route with a clear commuter rationale.
@MainActor
public final class TripPlannerService: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    public static let shared = TripPlannerService()

    @Published public private(set) var completions: [MKLocalSearchCompletion] = []
    @Published public private(set) var itineraries: [TripItinerary] = []
    @Published public var previewedItinerary: TripItinerary?
    @Published public var sortOption: TripSortOption = .fastest
    @Published public var preferSheltered: Bool = false
    @Published public private(set) var isSearchingDestinations: Bool = false
    @Published public private(set) var isPlanning: Bool = false
    @Published public private(set) var planError: String?

    private let completer: MKLocalSearchCompleter
    private var searchTask: Task<Void, Never>?
    private var activePlanToken: UUID = UUID()

    public override init() {
        let c = MKLocalSearchCompleter()
        c.resultTypes = [.pointOfInterest, .address, .query]
        c.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 22.3193, longitude: 114.1694),
            span: MKCoordinateSpan(latitudeDelta: 0.45, longitudeDelta: 0.55)
        )
        self.completer = c
        super.init()
        c.delegate = self
    }

    /// Dynamically sorted itineraries based on the user's active `sortOption`,
    /// always floating live active-service routes above routes with off-hour warnings.
    public var sortedItineraries: [TripItinerary] {
        itineraries.sorted { lhs, rhs in
            let lWarn = lhs.warningNote != nil
            let rWarn = rhs.warningNote != nil
            if lWarn != rWarn { return !lWarn }

            switch sortOption {
            case .fastest:
                return Self.commuterRankScore(lhs, preferSheltered: preferSheltered)
                    < Self.commuterRankScore(rhs, preferSheltered: preferSheltered)
            case .leastWalk:
                if abs(lhs.totalWalkMeters - rhs.totalWalkMeters) > 30 {
                    return lhs.totalWalkMeters < rhs.totalWalkMeters
                }
                return lhs.totalMinutes < rhs.totalMinutes
            case .fewestTransfers:
                if lhs.transferCount != rhs.transferCount {
                    return lhs.transferCount < rhs.transferCount
                }
                return lhs.totalMinutes < rhs.totalMinutes
            case .cheapest:
                let lFare = lhs.legs.isEmpty ? 0.0 : lhs.totalEstimatedFareHKD
                let rFare = rhs.legs.isEmpty ? 0.0 : rhs.totalEstimatedFareHKD
                if abs(lFare - rFare) > 0.1 {
                    return lFare < rFare
                }
                return lhs.totalMinutes < rhs.totalMinutes
            }
        }
    }

    /// Autocompletes real Hong Kong places, malls, MTR/LRT stations, and addresses via `MKLocalSearchCompleter`.
    public func searchDestinations(query: String, near region: MKCoordinateRegion) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchTask?.cancel()
        guard !trimmed.isEmpty else {
            completer.queryFragment = ""
            completions = []
            isSearchingDestinations = false
            return
        }

        isSearchingDestinations = true
        let targetCenter = region.center
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 140_000_000)
            guard !Task.isCancelled else { return }
            self.completer.region = MKCoordinateRegion(
                center: targetCenter,
                span: MKCoordinateSpan(latitudeDelta: 0.25, longitudeDelta: 0.30)
            )
            self.completer.queryFragment = trimmed
        }
    }

    /// Resolves a tapped `MKLocalSearchCompletion` into exact coordinates & place name.
    public func resolveCompletion(_ completion: MKLocalSearchCompletion) async -> (name: String, subtitle: String, coordinate: CLLocationCoordinate2D)? {
        let request = MKLocalSearch.Request(completion: completion)
        request.region = completer.region
        guard let response = try? await MKLocalSearch(request: request).start(),
              let item = response.mapItems.first else {
            return nil
        }
        let title = item.name ?? completion.title
        return (title, completion.subtitle, item.placemark.coordinate)
    }

    // MARK: - MKLocalSearchCompleterDelegate

    nonisolated public func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = Array(completer.results.prefix(10))
        Task { @MainActor in
            self.completions = results
            self.isSearchingDestinations = false
        }
    }

    nonisolated public func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.isSearchingDestinations = false
        }
    }

    /// Runs the commuter-intelligent 4-round RAPTOR search from `origin` to `destination`,
    /// fact-checks real `MKDirections` footpaths & chained live ETAs, prunes dominated routes, and labels reasoning.
    public func planTrip(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        destinationName: String,
        allStops: [BusStop],
        routesById: [String: BusRoute],
        routeStopsGraph: [String: [String]]
    ) async {
        let token = UUID()
        activePlanToken = token
        isPlanning = true
        planError = nil
        itineraries = []
        previewedItinerary = nil

        let sheltered = preferSheltered
        let now = Date()
        let activeAlerts = TrafficAlertService.shared.alerts
        let candidates = await Task.detached(priority: .userInitiated) {
            Self.runIntelligentRAPTOR(
                origin: origin,
                destination: destination,
                destinationName: destinationName,
                allStops: allStops,
                routesById: routesById,
                routeStopsGraph: routeStopsGraph,
                preferSheltered: sheltered,
                referenceDate: now,
                trafficAlerts: activeAlerts
            )
        }.value

        // Cancellation guard: never let a slower older search overwrite a newer query
        guard activePlanToken == token, !Task.isCancelled else { return }

        if candidates.isEmpty {
            planError = LocalizationHelper.text(
                en: "No transit routes found within walking distance.",
                tc: "步行範圍內找不到合適的公共交通路線。"
            )
            isPlanning = false
            return
        }

        // Verify top 6 candidates to avoid MKDirections / API storms
        var enriched: [TripItinerary] = []
        await withTaskGroup(of: TripItinerary.self) { group in
            for candidate in candidates.prefix(6) {
                group.addTask {
                    await self.verifyAndEnrichItinerary(candidate, routesById: routesById)
                }
            }
            for await item in group {
                enriched.append(item)
            }
        }

        guard activePlanToken == token, !Task.isCancelled else { return }

        let refined = Self.pruneAndAnnotateVerifiedItineraries(enriched, preferSheltered: sheltered)
        itineraries = refined
        if refined.isEmpty {
            planError = LocalizationHelper.text(
                en: "No practical transit routes currently operating for this trip.",
                tc: "現時沒有合適營運中的公共交通路線。"
            )
        }
        isPlanning = false
    }

    /// Asynchronously snaps road-based legs (`KMB`, `Citybus`, `GMB`, `NLB`) in an itinerary to real streets.
    public func enrichRoadGeometry(for itinerary: TripItinerary) async {
        var updated = itinerary
        var changed = false
        for idx in 0..<updated.legs.count {
            let leg = updated.legs[idx]
            if !leg.busOperator.isRailOrWater && leg.roadPolyline.isEmpty && leg.stopCoordinates.count >= 2 {
                let snapped = await RouteGeometryService.shared.snapRoadPolyline(
                    routeKey: "LEG:\(leg.busOperator.rawValue):\(leg.routeCode):\(leg.boardingStop.stopId):\(leg.alightingStop.stopId)",
                    stops: leg.stopCoordinates,
                    busOperator: leg.busOperator
                )
                if snapped.count >= 2 {
                    updated.legs[idx].roadPolyline = snapped
                    changed = true
                }
            }
        }
        if changed {
            if previewedItinerary?.id == itinerary.id {
                previewedItinerary = updated
            }
            if let i = itineraries.firstIndex(where: { $0.id == itinerary.id }) {
                itineraries[i] = updated
            }
        }
    }

    // MARK: - Intelligent 4-Round RAPTOR Core ("Think Like a Local")

    private struct LabelState: Sendable {
        let generalizedCost: Double
        let actualMinutes: Int
        let totalPathMeters: Double
        let legs: [TripLeg]
        let transferWalks: [Double]
        let initialWalkMeters: Double
        let usedRouteCodes: Set<String>
    }

    /// Exposed `internal nonisolated` so unit tests can directly benchmark commuter routing quality.
    nonisolated static func runIntelligentRAPTOR(
        origin: CLLocationCoordinate2D,
        destination: CLLocationCoordinate2D,
        destinationName: String,
        allStops: [BusStop],
        routesById: [String: BusRoute],
        routeStopsGraph: [String: [String]],
        preferSheltered: Bool,
        referenceDate: Date = Date(),
        trafficAlerts: [TrafficAlert] = []
    ) -> [TripItinerary] {
        let directMeters = fastMeters(origin.latitude, origin.longitude, destination.latitude, destination.longitude)
        let directWalkMins = max(1, Int(ceil(directMeters / 75.0)))
        let walkWeight: Double = preferSheltered ? 2.35 : 1.45
        let involvesAirportOrLantau = (origin.longitude < 113.965 && origin.latitude < 22.355)
            || (destination.longitude < 113.965 && destination.latitude < 22.355)

        // Max reasonable physical path detour allowed (allows cross-harbour tunnel curves while blocking wild loops)
        let maxAllowedTripMeters = max(directMeters * 2.55 + 2600.0, directMeters + 7800.0)

        var stopByMemberId: [String: BusStop] = [:]
        stopByMemberId.reserveCapacity(allStops.count * 2)
        for stop in allStops {
            stopByMemberId[stop.id] = stop
            for m in stop.members {
                stopByMemberId["\(m.busOperator.rawValue):\(m.stopId)"] = stop
            }
        }

        let cellSize = 0.0035 // ~390m
        var grid: [Int64: [BusStop]] = [:]
        grid.reserveCapacity(1600)
        for stop in allStops {
            let r = Int(floor(stop.latitude / cellSize))
            let c = Int(floor(stop.longitude / cellSize))
            let key = (Int64(r) << 32) | Int64(UInt32(bitPattern: Int32(c)))
            grid[key, default: []].append(stop)
        }

        func nearbyStops(to coord: CLLocationCoordinate2D, maxMeters: Double) -> [(stop: BusStop, dist: Double)] {
            let r = Int(floor(coord.latitude / cellSize))
            let c = Int(floor(coord.longitude / cellSize))
            let span = max(1, Int(ceil(maxMeters / 380.0)))
            var out: [(BusStop, Double)] = []
            for dr in -span...span {
                for dc in -span...span {
                    let key = (Int64(r + dr) << 32) | Int64(UInt32(bitPattern: Int32(c + dc)))
                    for s in grid[key] ?? [] {
                        let d = fastMeters(coord.latitude, coord.longitude, s.latitude, s.longitude)
                        if d <= maxMeters {
                            out.append((s, d))
                        }
                    }
                }
            }
            return out.sorted { $0.1 < $1.1 }
        }

        // Filter out routes currently outside their operating hours, tourist/event routes, or non-airport A-buses on short urban trips
        var activeRouteStopsGraph: [String: [String]] = [:]
        activeRouteStopsGraph.reserveCapacity(routeStopsGraph.count)
        for (rid, stopIds) in routeStopsGraph {
            let op = operatorFromRouteId(rid)
            let meta = routesById[rid]
            let code = meta?.routeCode ?? rid.split(separator: ":").dropFirst().first.map(String.init) ?? rid
            if !involvesAirportOrLantau && (op == .kmb || op == .citybus) {
                let u = code.uppercased()
                if (u.hasPrefix("A") || u.hasPrefix("NA")) && u.dropFirst(u.hasPrefix("NA") ? 2 : 1).first?.isNumber == true {
                    continue
                }
            }
            if isOffHoursRoute(busOperator: op, routeCode: code, routeMeta: meta, at: referenceDate) {
                continue
            }
            activeRouteStopsGraph[rid] = stopIds
        }

        var stopToRouteIndices: [String: [(routeId: String, index: Int)]] = [:]
        for (rid, stopIds) in activeRouteStopsGraph {
            for (idx, sid) in stopIds.enumerated() {
                stopToRouteIndices[sid, default: []].append((rid, idx))
            }
        }

        let maxOriginWalk = preferSheltered ? 560.0 : 720.0
        var startStops = nearbyStops(to: origin, maxMeters: maxOriginWalk)
        if startStops.count < 8 {
            startStops = nearbyStops(to: origin, maxMeters: 950)
        }
        // Always ensure nearby MTR / Light Rail stations within 850m are included as origin candidates!
        let nearbyRailStarts = nearbyStops(to: origin, maxMeters: 850).filter {
            $0.stop.busOperator == .mtr || $0.stop.busOperator == .lrt
        }
        var seenStartIds = Set<String>()
        var combinedStarts: [(stop: BusStop, dist: Double)] = []
        for item in (Array(startStops.prefix(46)) + nearbyRailStarts) where seenStartIds.insert(item.stop.id).inserted {
            combinedStarts.append(item)
        }

        // Collect all non-rail routes directly boardable near origin (<= 550m) so Round 2+ never wastes a transfer
        // boarding a bus route you could already board right at your origin (e.g. blocks 20A -> 22S or 5R -> 22!).
        var originDirectRoadRoutes = Set<String>()
        for item in combinedStarts where item.dist <= 550.0 {
            for m in item.stop.members where m.busOperator != .mtr && m.busOperator != .lrt {
                let memberId = "\(m.busOperator.rawValue):\(m.stopId)"
                for entry in stopToRouteIndices[memberId] ?? [] {
                    originDirectRoadRoutes.insert(routeCodeKey(routeId: entry.routeId, routesById: routesById))
                }
            }
        }

        var bestLabelsByStop: [String: [LabelState]] = [:]
        var markedStopIds = Set<String>()

        func insertLabel(_ state: LabelState, forStopId stopId: String) -> Bool {
            let firstKey = state.legs.first.map { "\($0.busOperator.rawValue):\($0.routeCode)" } ?? "WALK"
            var list = bestLabelsByStop[stopId] ?? []
            if let existingIdx = list.firstIndex(where: {
                ($0.legs.first.map { "\($0.busOperator.rawValue):\($0.routeCode)" } ?? "WALK") == firstKey
            }) {
                if state.generalizedCost + 0.1 < list[existingIdx].generalizedCost {
                    list[existingIdx] = state
                    list.sort { $0.generalizedCost < $1.generalizedCost }
                    bestLabelsByStop[stopId] = list
                    return true
                }
                return false
            }
            if list.count < 5 || state.generalizedCost < (list.last?.generalizedCost ?? Double.greatestFiniteMagnitude) {
                list.append(state)
                list.sort { $0.generalizedCost < $1.generalizedCost }
                if list.count > 5 { list.removeLast() }
                bestLabelsByStop[stopId] = list
                return true
            }
            return false
        }

        for (stop, dist) in combinedStarts {
            let walkMins = max(1, Int(ceil(dist / 75.0)))
            let longWalkPenalty = dist > 550 ? (dist - 550) / 55.0 : 0
            let gCost = Double(walkMins) * walkWeight + longWalkPenalty
            _ = insertLabel(
                LabelState(
                    generalizedCost: gCost,
                    actualMinutes: walkMins,
                    totalPathMeters: dist,
                    legs: [],
                    transferWalks: [],
                    initialWalkMeters: dist,
                    usedRouteCodes: []
                ),
                forStopId: stop.id
            )
            markedStopIds.insert(stop.id)
        }

        // Destination stops: tight radius preferred, plus nearby MTR/LRT stations up to 850m
        var rawDestStops = nearbyStops(to: destination, maxMeters: 620)
        let destRailStops = nearbyStops(to: destination, maxMeters: 850).filter {
            $0.stop.busOperator == .mtr || $0.stop.busOperator == .lrt
        }
        rawDestStops.append(contentsOf: destRailStops)
        if rawDestStops.isEmpty {
            rawDestStops = nearbyStops(to: destination, maxMeters: 950)
        }
        let destStops = Dictionary(
            rawDestStops.map { ($0.stop.id, $0.dist) },
            uniquingKeysWith: { min($0, $1) }
        )

        var completedItineraries: [TripItinerary] = []
        let maxRounds = 4

        if directMeters <= 1250 {
            completedItineraries.append(
                TripItinerary(
                    id: "WALK:\(Int(directMeters))",
                    originCoordinate: origin,
                    destinationCoordinate: destination,
                    destinationName: destinationName,
                    legs: [],
                    initialWalkMeters: directMeters,
                    initialWalkMinutes: directWalkMins,
                    transferWalkMeters: [],
                    finalWalkMeters: 0,
                    finalWalkMinutes: 0,
                    totalMinutes: directWalkMins,
                    totalEstimatedFareHKD: 0,
                    recommendationReason: LocalizationHelper.text(en: "Direct Walk", tc: "直接步行"),
                    verificationBadges: [LocalizationHelper.text(en: "Direct walk", tc: "直接步行")],
                    warningNote: nil,
                    isLiveVerified: true
                )
            )
        }

        for round in 1...maxRounds {
            if markedStopIds.isEmpty { break }
            var nextMarkedStops = Set<String>()
            var newlyImprovedStops: [(stop: BusStop, state: LabelState)] = []

            var routesToScan: [String: (routeId: String, boardingStop: BusStop, boardingIdx: Int, state: LabelState)] = [:]
            for stopId in markedStopIds {
                guard let stop = stopByMemberId[stopId],
                      let labels = bestLabelsByStop[stop.id] else { continue }

                for label in labels {
                    // Only expand labels with `round - 1` legs in round `round`!
                    // (Prevents stale earlier-round labels from re-scanning with wrong round semantics)
                    if label.legs.count != round - 1 { continue }

                    let firstKey = label.legs.first.map { "\($0.busOperator.rawValue):\($0.routeCode)" } ?? "START"
                    for m in stop.members {
                        let memberId = "\(m.busOperator.rawValue):\(m.stopId)"
                        for entry in stopToRouteIndices[memberId] ?? [] {
                            // Use full routeId so TKL shuttle <-> main line and LRT 705/706 branch continuations are allowed,
                            // and outbound near origin doesn't block taking inbound on a transfer leg!
                            if label.usedRouteCodes.contains(entry.routeId) { continue }
                            let op = operatorFromRouteId(entry.routeId)
                            let codeKey = routeCodeKey(routeId: entry.routeId, routesById: routesById)
                            if op != .mtr && op != .lrt && round >= 2 && originDirectRoadRoutes.contains(codeKey) {
                                // Only block exact same road route variant near origin
                                if label.usedRouteCodes.contains(codeKey) { continue }
                            }

                            let scanKey = "\(entry.routeId)|\(firstKey)"
                            if let existing = routesToScan[scanKey] {
                                // Prefer earlier boarding index along the route OR strictly better generalizedCost
                                if label.generalizedCost < existing.state.generalizedCost {
                                    routesToScan[scanKey] = (entry.routeId, stop, entry.index, label)
                                }
                            } else {
                                routesToScan[scanKey] = (entry.routeId, stop, entry.index, label)
                            }
                        }
                    }
                }
            }

            for (_, boardInfo) in routesToScan {
                let routeId = boardInfo.routeId
                guard let stopSequence = activeRouteStopsGraph[routeId],
                      boardInfo.boardingIdx + 1 < stopSequence.count else { continue }

                let op = operatorFromRouteId(routeId)
                let routeMeta = routesById[routeId]
                let routeCode = routeMeta?.routeCode ?? routeId.split(separator: ":").dropFirst().first.map(String.init) ?? routeId
                let displayName = op == .mtr
                    ? MTRStationDirectory.localizedLineName(routeCode)
                    : routeCode

                // Mode-aware transfer wait & perceived transfer friction
                let prevLeg = boardInfo.state.legs.last
                let (waitMins, transferFriction) = transferWaitAndFriction(
                    previousLeg: prevLeg,
                    nextOperator: op,
                    boardingStop: boardInfo.boardingStop,
                    preferSheltered: preferSheltered
                )

                let isExpressBus = isExpressBusRoute(busOperator: op, routeCode: routeCode)
                let boardLat = boardInfo.boardingStop.latitude
                let boardLon = boardInfo.boardingStop.longitude
                let prevDistToDest: Double
                if let prevAlight = prevLeg?.alightingStop {
                    prevDistToDest = fastMeters(prevAlight.latitude, prevAlight.longitude, destination.latitude, destination.longitude)
                } else {
                    prevDistToDest = directMeters
                }

                var cumulativeSegmentMeters: Double = 0
                var prevLat = boardLat
                var prevLon = boardLon
                var minDistToDestSeenAlongRoute = fastMeters(boardLat, boardLon, destination.latitude, destination.longitude)

                for alightIdx in (boardInfo.boardingIdx + 1)..<stopSequence.count {
                    let alightMemberId = stopSequence[alightIdx]
                    guard let alightStop = stopByMemberId[alightMemberId] else { continue }

                    let stepMeters = fastMeters(prevLat, prevLon, alightStop.latitude, alightStop.longitude)
                    cumulativeSegmentMeters += stepMeters
                    prevLat = alightStop.latitude
                    prevLon = alightStop.longitude

                    let hops = alightIdx - boardInfo.boardingIdx
                    let totalTripMetersSoFar = boardInfo.state.totalPathMeters + cumulativeSegmentMeters

                    // Guard 1: Stop scanning if cumulative physical trip path exceeds reasonable detour bound
                    if totalTripMetersSoFar > maxAllowedTripMeters {
                        break
                    }

                    // Guard 2: Block circular/looping segments that wind around a terminus (> 2.4x chord + 1.2km)
                    let chordMeters = fastMeters(boardLat, boardLon, alightStop.latitude, alightStop.longitude)
                    if cumulativeSegmentMeters > chordMeters * 2.4 + 1200.0 {
                        continue
                    }

                    // Guard 3: Anti-backtracking past closest approach on this same route
                    let alightDistToDest = fastMeters(alightStop.latitude, alightStop.longitude, destination.latitude, destination.longitude)
                    if alightDistToDest < minDistToDestSeenAlongRoute {
                        minDistToDestSeenAlongRoute = alightDistToDest
                    } else if alightDistToDest > minDistToDestSeenAlongRoute + 450.0 {
                        // This route has already passed its closest point to the destination and is now heading away!
                        continue
                    }

                    // Guard 4: Reject pointless micro-hops on road vehicles (waiting + paying full fare to go 300m!)
                    if op != .mtr && op != .lrt {
                        if round == 1 && cumulativeSegmentMeters < 420.0 {
                            continue
                        }
                        if round >= 2 && (hops < 2 && cumulativeSegmentMeters < 680.0) {
                            continue
                        }
                    }

                    // Physics-based ride time combining dwell + actual road/rail speed
                    let rideMins = estimatePhysicsRideMinutes(
                        busOperator: op,
                        isExpressBus: isExpressBus,
                        hops: hops,
                        segmentMeters: cumulativeSegmentMeters
                    )

                    let legFare = estimateLegFareHKD(
                        busOperator: op,
                        routeMeta: routeMeta,
                        boardingStop: boardInfo.boardingStop,
                        alightingStop: alightStop,
                        hops: hops
                    )

                    let inVehicleWeight: Double = (op == .mtr || op == .lrt) ? (preferSheltered ? 0.88 : 0.96) : 1.08
                    let extraFareFriction: Double = round >= 2 && op != .mtr ? min(4.0, legFare * 0.25) : 0.0

                    // Traffic disruption penalty from live TD Special Traffic News XML
                    let matchingAlerts = TrafficAlertService.matchingAlerts(
                        forLegRouteCode: routeCode,
                        busOperator: op,
                        stopNames: [boardInfo.boardingStop.nameEN, boardInfo.boardingStop.nameTC, alightStop.nameEN, alightStop.nameTC],
                        in: trafficAlerts
                    )
                    var alertPenaltyMins = 0.0
                    for alert in matchingAlerts {
                        if op == .mtr && alert.severity == .high {
                            alertPenaltyMins = max(alertPenaltyMins, 25.0)
                        } else if alert.severity == .high {
                            alertPenaltyMins = max(alertPenaltyMins, 15.0)
                        } else if alert.severity == .medium {
                            alertPenaltyMins = max(alertPenaltyMins, 8.0)
                        }
                    }

                    let nextActualMins = boardInfo.state.actualMinutes + waitMins + rideMins
                    let nextGeneralizedCost = boardInfo.state.generalizedCost
                        + Double(waitMins)
                        + transferFriction
                        + Double(rideMins) * inVehicleWeight
                        + extraFareFriction
                        + alertPenaltyMins

                    let legStops = stopSequence[boardInfo.boardingIdx...alightIdx].compactMap { stopByMemberId[$0] }
                    let expectedDir: String
                    if op == .mtr {
                        let isUp = MTRExitAndCarriageDirectory.determineIsMovingUp(
                            lineCode: routeCode,
                            from: boardInfo.boardingStop.stopId,
                            to: alightStop.stopId
                        )
                        expectedDir = isUp ? "UP" : "DOWN"
                    } else {
                        expectedDir = routeMeta?.direction ?? ""
                    }
                    let leg = TripLeg(
                        id: "\(round):\(routeId):\(boardInfo.boardingStop.stopId)->\(alightStop.stopId)",
                        busOperator: op,
                        routeCode: routeCode,
                        displayRouteName: displayName,
                        boardingStop: boardInfo.boardingStop,
                        alightingStop: alightStop,
                        stopCount: hops,
                        stopCoordinates: legStops,
                        estimatedRideMinutes: rideMins,
                        liveWaitMinutes: nil,
                        nextDepartureDate: nil,
                        serviceHours: routeMeta?.formattedServiceHours,
                        estimatedFareHKD: legFare,
                        direction: expectedDir,
                        terminusEN: routeMeta?.destEN ?? "",
                        terminusTC: routeMeta?.destTC ?? ""
                    )

                    var newUsed = boardInfo.state.usedRouteCodes
                    newUsed.insert(routeId)
                    let newState = LabelState(
                        generalizedCost: nextGeneralizedCost,
                        actualMinutes: nextActualMins,
                        totalPathMeters: totalTripMetersSoFar,
                        legs: boardInfo.state.legs + [leg],
                        transferWalks: boardInfo.state.transferWalks,
                        initialWalkMeters: boardInfo.state.initialWalkMeters,
                        usedRouteCodes: newUsed
                    )

                    // Check if this alighting stop reaches the destination
                    if let finalWalkDist = destStops[alightStop.id] {
                        // Guard 5: On a transfer leg, the final stop MUST actually bring you meaningfully closer
                        // to the destination than the previous leg already did! (Prevents 22S -> 27X -> walk 878m!)
                        let improvesOnPrevLeg = (round == 1) || (finalWalkDist + 280.0 < prevDistToDest)
                        if improvesOnPrevLeg {
                            let finalWalkMins = max(1, Int(ceil(finalWalkDist / 75.0)))
                            let totalActual = nextActualMins + finalWalkMins
                            if directMeters > 1250 || totalActual < directWalkMins + 5 {
                                let totalFare = estimateTotalItineraryFareHKD(legs: newState.legs)
                                var badges: [String] = []
                                if preferSheltered {
                                    badges.append(LocalizationHelper.text(en: "Rain-Smart", tc: "避雨優先"))
                                }
                                var warningNote: String? = nil
                                var routeAlerts: [TrafficAlert] = []
                                if !trafficAlerts.isEmpty {
                                    var seenAlertIds = Set<String>()
                                    for l in newState.legs {
                                        let hits = TrafficAlertService.matchingAlerts(
                                            forLegRouteCode: l.routeCode,
                                            busOperator: l.busOperator,
                                            stopNames: [l.boardingStop.nameEN, l.boardingStop.nameTC, l.alightingStop.nameEN, l.alightingStop.nameTC],
                                            in: trafficAlerts
                                        )
                                        for h in hits where seenAlertIds.insert(h.id).inserted {
                                            routeAlerts.append(h)
                                        }
                                    }
                                    if let top = routeAlerts.first {
                                        warningNote = "⚠️ \(top.localizedDetail) — \(top.localizedLocation)"
                                    }
                                }

                                let enrichedLegs = enrichMTRExitsAndCarriages(legs: newState.legs, destinationCoordinate: destination)
                                completedItineraries.append(
                                    TripItinerary(
                                        id: enrichedLegs.map(\.id).joined(separator: "|"),
                                        originCoordinate: origin,
                                        destinationCoordinate: destination,
                                        destinationName: destinationName,
                                        legs: enrichedLegs,
                                        initialWalkMeters: newState.initialWalkMeters,
                                        initialWalkMinutes: max(1, Int(ceil(newState.initialWalkMeters / 75.0))),
                                        transferWalkMeters: newState.transferWalks,
                                        finalWalkMeters: finalWalkDist,
                                        finalWalkMinutes: finalWalkMins,
                                        totalMinutes: totalActual,
                                        totalEstimatedFareHKD: totalFare,
                                        verificationBadges: badges,
                                        warningNote: warningNote,
                                        isLiveVerified: false,
                                        trafficAlerts: routeAlerts
                                    )
                                )
                            }
                        }
                    }

                    // Expand to next transfer round ONLY if this leg moved closer to destination or reached a rail interchange
                    let makesProgressOrRailHub = (alightDistToDest < prevDistToDest + 350.0)
                        || (alightStop.busOperator == .mtr || alightStop.busOperator == .lrt)
                    if makesProgressOrRailHub && insertLabel(newState, forStopId: alightStop.id) {
                        newlyImprovedStops.append((alightStop, newState))
                        nextMarkedStops.insert(alightStop.id)
                    }
                }
            }

            if round < maxRounds {
                let maxTransferMeters = preferSheltered ? 220.0 : 280.0
                for (stop, state) in newlyImprovedStops {
                    // Standard walking transfers (≤280m)
                    var candidates: [(stop: BusStop, dist: Double)] = nearbyStops(to: stop.coordinate, maxMeters: maxTransferMeters)
                    // Official HK linked rail interchange complexes (e.g. CEN↔HOK 345m, TST↔ETS 395m, MOK↔MKK 483m)
                    if let linkedCodes = Self.officialInterchangeLinks[stop.stopId] {
                        for code in linkedCodes {
                            if let partner = stopByMemberId["MTR:\(code)"] ?? stopByMemberId["LRT:\(code)"] {
                                let d = fastMeters(stop.latitude, stop.longitude, partner.latitude, partner.longitude)
                                if !candidates.contains(where: { $0.stop.id == partner.id }) {
                                    candidates.append((partner, d))
                                }
                            }
                        }
                    }
                    for (neighbor, walkDist) in candidates {
                        if neighbor.id == stop.id { continue }
                        let walkMins = max(1, Int(ceil(walkDist / 75.0)))
                        let transferState = LabelState(
                            generalizedCost: state.generalizedCost + Double(walkMins) * walkWeight,
                            actualMinutes: state.actualMinutes + walkMins,
                            totalPathMeters: state.totalPathMeters + walkDist,
                            legs: state.legs,
                            transferWalks: state.transferWalks + [walkDist],
                            initialWalkMeters: state.initialWalkMeters,
                            usedRouteCodes: state.usedRouteCodes
                        )
                        if insertLabel(transferState, forStopId: neighbor.id) {
                            nextMarkedStops.insert(neighbor.id)
                        }
                    }
                }
            }

            markedStopIds = nextMarkedStops
        }

        return compactAndDiversifyCandidates(completedItineraries, preferSheltered: preferSheltered)
    }

    // MARK: - Transit Physics & Commuter Cost Helpers

    /// Fast zero-allocation equirectangular distance in meters calibrated for Hong Kong (~22.32°N).
    @inline(__always)
    private nonisolated static func fastMeters(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let dy = (lat2 - lat1) * 111_132.0
        let dx = (lon2 - lon1) * 102_915.0
        return (dx * dx + dy * dy).squareRoot()
    }

    private nonisolated static func isExpressBusRoute(busOperator: BusOperator, routeCode: String) -> Bool {
        guard busOperator == .kmb || busOperator == .citybus else { return false }
        let u = routeCode.uppercased()
        if u.hasPrefix("A") || u.hasPrefix("E") || u.hasPrefix("9") || u.hasPrefix("B") { return true }
        if u.hasSuffix("X") || u.hasSuffix("P") || u.hasSuffix("S") { return true }
        return false
    }

    private nonisolated static func estimatePhysicsRideMinutes(
        busOperator: BusOperator,
        isExpressBus: Bool,
        hops: Int,
        segmentMeters: Double
    ) -> Int {
        let avgHop = segmentMeters / Double(max(1, hops))
        let dwellPerStop: Double
        let speedMetersPerMin: Double

        switch busOperator {
        case .mtr:
            dwellPerStop = 0.52
            speedMetersPerMin = 920.0  // ~55 km/h underground/viaduct
        case .lrt:
            dwellPerStop = 0.60
            speedMetersPerMin = 460.0  // ~27.6 km/h
        case .tram:
            dwellPerStop = 0.55
            speedMetersPerMin = 240.0  // ~14.4 km/h streetcar
        case .ferry:
            dwellPerStop = 0.0
            speedMetersPerMin = 390.0  // ~12.6 knots
        case .gmb:
            dwellPerStop = 0.42
            speedMetersPerMin = avgHop > 800 ? 600.0 : 430.0
        case .kmb, .citybus, .nlb:
            if isExpressBus || avgHop > 850.0 {
                dwellPerStop = 0.50
                speedMetersPerMin = 670.0 // ~40 km/h highway / tunnel corridor
            } else {
                dwellPerStop = 0.65
                speedMetersPerMin = 370.0 // ~22.2 km/h HK urban street traffic
            }
        }

        let rawMins = Double(hops) * dwellPerStop + (segmentMeters / speedMetersPerMin)
        return max(2, Int(ceil(rawMins)))
    }

    private nonisolated static func transferWaitAndFriction(
        previousLeg: TripLeg?,
        nextOperator: BusOperator,
        boardingStop: BusStop,
        preferSheltered: Bool
    ) -> (waitMins: Int, frictionCost: Double) {
        guard let prev = previousLeg else {
            // Initial boarding wait
            let initialWait = (nextOperator == .mtr || nextOperator == .lrt) ? 3 : 5
            return (initialWait, 0.0)
        }

        let samePhysicalStop = (prev.alightingStop.id == boardingStop.id)

        // 1. Inside-Station MTR -> MTR Cross-Platform / Paid-Area Interchange
        if prev.busOperator == .mtr && nextOperator == .mtr && samePhysicalStop {
            return (3, 2.0)
        }
        // 2. MTR <-> Light Rail Integrated Interchange (Tuen Mun / Siu Hong / Tin Shui Wai / Yuen Long)
        if (prev.busOperator == .mtr && nextOperator == .lrt) || (prev.busOperator == .lrt && nextOperator == .mtr) {
            return (3, 3.0)
        }
        // 3. Bus/Minibus <-> MTR Rail Interchange (classic HK feeder -> trunk pattern!)
        if prev.busOperator == .mtr || nextOperator == .mtr {
            return (nextOperator == .mtr ? 3 : 5, preferSheltered ? 4.0 : 5.0)
        }
        // 4. Same-Stop Bus-to-Bus Interchange (BBI, 0m walk)
        if samePhysicalStop {
            return (5, 5.5)
        }
        // 5. Cross-street Bus/Minibus transfer (headway uncertainty + crossing streets)
        return (5, preferSheltered ? 10.0 : 8.0)
    }

    /// Composite commuter preference score used to rank routes like a seasoned HK local.
    private nonisolated static func commuterRankScore(_ item: TripItinerary, preferSheltered: Bool) -> Double {
        if item.legs.isEmpty {
            return Double(item.totalMinutes) * (preferSheltered ? 1.8 : 1.15)
        }
        let walkWeight = preferSheltered ? 0.024 : 0.011
        let longWalkPenalty = item.totalWalkMeters > 600 ? (item.totalWalkMeters - 600) * 0.022 : 0
        let transferCost = Double(item.transferCount) * 6.0
        let fareFactor = item.totalEstimatedFareHKD * 0.22
        let allRailBonus = item.legs.allSatisfy({ $0.busOperator == .mtr || $0.busOperator == .lrt }) ? -2.2 : 0.0
        return Double(item.totalMinutes) + item.totalWalkMeters * walkWeight + longWalkPenalty + transferCost + fareFactor + allRailBonus
    }

    /// Official Hong Kong out-of-station linked rail interchange complexes (>280m apart on map).
    private nonisolated static let officialInterchangeLinks: [String: [String]] = [
        "CEN": ["HOK"], "HOK": ["CEN"],
        "TST": ["ETS"], "ETS": ["TST"],
        "MOK": ["MKK"], "MKK": ["MOK"],
        "KOW": ["AUS"], "AUS": ["KOW"],
        "TUM": ["295"], "295": ["TUM"],
        "SIH": ["100"], "100": ["SIH"],
        "TIS": ["430"], "430": ["TIS"],
        "YUL": ["600"], "600": ["YUL"]
    ]

    /// Checks whether a route is off-hours, tourist-sightseeing, special event/recreation, or rush-hour-only off-peak.
    /// Now enforces HK operating windows across ALL 8 modes (including MTR, LRT, Tram & Ferry!).
    private nonisolated static func isOffHoursRoute(
        busOperator: BusOperator,
        routeCode: String,
        routeMeta: BusRoute?,
        at date: Date
    ) -> Bool {
        var hkCal = Calendar(identifier: .gregorian)
        hkCal.timeZone = TimeZone(identifier: "Asia/Hong_Kong") ?? .current
        let comps = hkCal.dateComponents([.weekday, .hour, .minute], from: date)
        let nowMins = (comps.hour ?? 12) * 60 + (comps.minute ?? 0)
        let weekday = comps.weekday ?? 2 // 1 = Sun, 7 = Sat
        let isWeekday = (2...6).contains(weekday)
        let isWeekdayRushHour = isWeekday && ((420...560).contains(nowMins) || (1035...1170).contains(nowMins))

        // Enforce real overnight closures for rail & tram (no 03:00 phantom MTR/LRT/Tram itineraries!)
        switch busOperator {
        case .mtr:
            // MTR operates ~05:45 (345) – 01:15 (75)
            return nowMins > 75 && nowMins < 345
        case .lrt:
            // Light Rail operates ~05:30 (330) – 01:10 (70)
            return nowMins > 70 && nowMins < 330
        case .tram:
            // Trams operate ~05:30 (330) – 00:15 (15)
            return nowMins > 15 && nowMins < 330
        case .ferry:
            // Fall through to firstBusTime/lastBusTime check below
            break
        case .kmb, .citybus, .gmb, .nlb:
            break
        }

        let upper = routeCode.uppercased()
        if busOperator == .kmb || busOperator == .citybus {
            // 1. Open-top tourist sightseeing routes (H1, H2, H1S, H2K, H20...)
            if upper.hasPrefix("H") && upper.dropFirst().first?.isNumber == true {
                return true
            }
            // 2. Event / Cruise Terminal / Concert / Holiday-only Recreation routes (*R)
            if upper.hasSuffix("R") && upper.dropLast().last?.isNumber == true {
                return true
            }
            // 3. Sha Tin & Happy Valley Racecourse-only routes (800-899)
            if let num = Int(upper.prefix(while: \.isNumber)), (800...899).contains(num) {
                return true
            }
        }

        let isNightCode = upper.hasPrefix("N") && (upper.count >= 2 && (upper.dropFirst().first?.isNumber == true || upper.hasPrefix("NA")))
        if isNightCode && (350..<1410).contains(nowMins) {
            return true
        }

        // Only filter peak-only P/S suffixes when GTFS firstBusTime is missing — keep regular all-day routes (e.g. 49, 15B, 23B)!
        if (busOperator == .kmb || busOperator == .citybus) && routeMeta?.firstBusTime == nil {
            let isLikelyPeakSpecial = upper.hasSuffix("P") || upper.hasSuffix("S") || upper.hasSuffix("X")
            if isLikelyPeakSpecial && !isWeekdayRushHour && (upper.hasSuffix("P") || upper.hasSuffix("S")) {
                return true
            }
        }

        guard let firstStr = routeMeta?.firstBusTime,
              let lastStr = routeMeta?.lastBusTime,
              let firstMins = parseHHMM(firstStr),
              let lastMins = parseHHMM(lastStr) else {
            return false
        }

        // Allow a generous +35 min buffer after last departure at origin (since downstream stops still see buses en route!)
        let bufferedLast = lastMins + 35
        let bufferedFirst = max(0, firstMins - 15)

        if firstMins <= lastMins {
            if bufferedLast >= 1440 {
                let wrappedEnd = bufferedLast - 1440
                return !(nowMins >= bufferedFirst || nowMins <= wrappedEnd)
            }
            return !(nowMins >= bufferedFirst && nowMins <= bufferedLast)
        } else {
            // Wraps past midnight (e.g. 05:30 -> 01:00 or 23:45 -> 05:00)
            let wrappedEnd = min(1440, lastMins + 35)
            return !(nowMins >= bufferedFirst || nowMins <= wrappedEnd)
        }
    }

    private nonisolated static func parseHHMM(_ raw: String) -> Int? {
        let parts = raw.prefix(5).split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return h * 60 + m
    }

    // MARK: - Candidate Compaction & Post-Verification Pruning

    private nonisolated static func compactAndDiversifyCandidates(_ raw: [TripItinerary], preferSheltered: Bool) -> [TripItinerary] {
        // 1. Keep best variant per route chain (merging joint KMB+Citybus cross-harbour routes like KMB 101 & Citybus 101)
        var bestPerChain: [String: TripItinerary] = [:]
        for item in raw {
            let normalizedChain: String
            if item.legs.isEmpty {
                normalizedChain = "WALK"
            } else {
                normalizedChain = item.legs.map { leg in
                    // Joint cross-harbour 1xx / 3xx / 6xx / 9xx routes share identical stops & joint headways
                    let isJointCrossHarbour = (leg.busOperator == .kmb || leg.busOperator == .citybus)
                        && (Int(leg.routeCode.prefix(while: \.isNumber)).map { (101...182).contains($0) || (601...694).contains($0) || (904...914).contains($0) } ?? false)
                    let opTag = isJointCrossHarbour ? "JOINT" : leg.busOperator.rawValue
                    return "\(opTag):\(leg.routeCode)"
                }.joined(separator: "->")
            }

            if let existing = bestPerChain[normalizedChain] {
                if commuterRankScore(item, preferSheltered: preferSheltered) < commuterRankScore(existing, preferSheltered: preferSheltered) {
                    bestPerChain[normalizedChain] = item
                }
            } else {
                bestPerChain[normalizedChain] = item
            }
        }

        let sorted = bestPerChain.values.sorted {
            commuterRankScore($0, preferSheltered: preferSheltered) < commuterRankScore($1, preferSheltered: preferSheltered)
        }

        // Record best Direct (0-transfer) itinerary per route code so we don't suggest pointless transfers off an already-direct bus
        var directByLeg1Code: [String: TripItinerary] = [:]
        for item in sorted where item.legs.count == 1 {
            let key = "\(item.legs[0].busOperator.rawValue):\(item.legs[0].routeCode)"
            if directByLeg1Code[key] == nil {
                directByLeg1Code[key] = item
            }
        }

        // 2. Bidirectional Hub Compaction:
        //    - Same Leg-1 -> multiple Leg-2 options (e.g. 22S -> [24, 27, 95]) => 1 card with Leg-2 alternatives
        //    - Multiple Leg-1 feeders -> same Leg-2 trunk & boarding stop (e.g. [27X, 16X, 98C] -> MTR TWL) => 1 card with Leg-1 alternatives
        var compacted: [TripItinerary] = []
        var outgoingHubIndices: [String: Int] = [:]
        var incomingTrunkIndices: [String: Int] = [:]

        for item in sorted {
            if item.legs.count >= 2 {
                let leg1 = item.legs[0]
                let leg2 = item.legs[1]
                let leg1Key = "\(leg1.busOperator.rawValue):\(leg1.routeCode)"

                // Skip getting off an already-direct route early unless the transfer saves >= 8 min or >= 280m walk
                if let direct = directByLeg1Code[leg1Key] {
                    let savesRealTime = item.totalMinutes + 8 <= direct.totalMinutes
                    let savesRealWalk = item.totalWalkMeters + 280.0 <= direct.totalWalkMeters
                    if !savesRealTime && !savesRealWalk {
                        continue
                    }
                }

                let outKey = "\(leg1Key)->\(item.legs.count)"
                if let existingIdx = outgoingHubIndices[outKey] {
                    if compacted[existingIdx].legs[0].alightingStop.id == leg1.alightingStop.id {
                        let altLabel = "\(leg2.busOperator.displayName) \(leg2.routeCode)"
                        if !compacted[existingIdx].legs[1].alternativeRoutes.contains(altLabel)
                            && compacted[existingIdx].legs[1].routeCode != leg2.routeCode
                            && compacted[existingIdx].legs[1].alternativeRoutes.count < 4 {
                            compacted[existingIdx].legs[1].alternativeRoutes.append(altLabel)
                        }
                    }
                    continue
                }

                let inTrunkKey = "\(item.legs.count)->\(leg2.busOperator.rawValue):\(leg2.routeCode)@\(leg2.boardingStop.id)"
                if let existingIdx = incomingTrunkIndices[inTrunkKey] {
                    let altFeeder = "\(leg1.busOperator.displayName) \(leg1.routeCode)"
                    if !compacted[existingIdx].legs[0].alternativeRoutes.contains(altFeeder)
                        && compacted[existingIdx].legs[0].routeCode != leg1.routeCode
                        && compacted[existingIdx].legs[0].alternativeRoutes.count < 4 {
                        compacted[existingIdx].legs[0].alternativeRoutes.append(altFeeder)
                    }
                    continue
                }

                outgoingHubIndices[outKey] = compacted.count
                incomingTrunkIndices[inTrunkKey] = compacted.count
            }
            compacted.append(item)
        }

        // 3. Preserve diverse Leg-1 choices (up to 10 clean candidates for live verification)
        var leg1KeysSeen = Set<String>()
        var diverse: [TripItinerary] = []
        for item in compacted {
            let leg1Key = item.legs.first.map { "\($0.busOperator.rawValue):\($0.routeCode):\(item.legs.count == 1 ? "D" : "T")" } ?? "WALK"
            if leg1KeysSeen.insert(leg1Key).inserted {
                diverse.append(item)
                if diverse.count >= 10 { break }
            }
        }
        return diverse
    }

    /// Post-verification "Think Like a Local" Pareto Dominance Filter & Commuter Reasoning Annotator.
    private nonisolated static func pruneAndAnnotateVerifiedItineraries(
        _ verified: [TripItinerary],
        preferSheltered: Bool
    ) -> [TripItinerary] {
        guard !verified.isEmpty else { return [] }

        // Separate live-ready routes from routes missing live ETAs (NEVER prune out traffic-alerted routes!)
        let activePool = verified.filter { $0.missingETANote == nil }
        let basePool = activePool.isEmpty ? verified : activePool

        // Filter out routes where real MKDirections street walking revealed an absurd >1.15km footpath
        // when cleaner <=700m-walk alternatives exist
        let hasReasonableWalkOption = basePool.contains { !$0.legs.isEmpty && $0.totalWalkMeters <= 750 }
        let walkCleaned = basePool.filter { item in
            if item.legs.isEmpty { return true }
            if hasReasonableWalkOption && (item.finalWalkMeters > 950 || item.totalWalkMeters > 1250) {
                return false
            }
            return true
        }
        let candidates = (walkCleaned.isEmpty ? basePool : walkCleaned).sorted {
            commuterRankScore($0, preferSheltered: preferSheltered) < commuterRankScore($1, preferSheltered: preferSheltered)
        }

        let fastestMins = candidates.map(\.totalMinutes).min() ?? 0
        let minWalk = candidates.filter({ !$0.legs.isEmpty }).map(\.totalWalkMeters).min() ?? 0
        let minFare = candidates.filter({ !$0.legs.isEmpty }).map(\.totalEstimatedFareHKD).min() ?? 0

        // Pareto & common-sense pruning: never show a transfer route that is strictly worse in time, transfers, and walking!
        var surviving: [TripItinerary] = []
        for cand in candidates {
            if cand.legs.isEmpty {
                surviving.append(cand)
                continue
            }

            let isDominated = surviving.contains { better in
                guard !better.legs.isEmpty else { return false }
                let timeBetterOrEqual = better.totalMinutes <= cand.totalMinutes
                let transfersBetterOrEqual = better.transferCount <= cand.transferCount
                let walkBetterOrEqual = better.totalWalkMeters <= cand.totalWalkMeters + 90
                let fareBetterOrEqual = better.totalEstimatedFareHKD <= cand.totalEstimatedFareHKD + 1.5
                let strictlyBetterSomewhere = better.totalMinutes < cand.totalMinutes
                    || better.transferCount < cand.transferCount
                    || better.totalWalkMeters + 120 < cand.totalWalkMeters
                return timeBetterOrEqual && transfersBetterOrEqual && walkBetterOrEqual && fareBetterOrEqual && strictlyBetterSomewhere
            }
            if isDominated { continue }

            // Drop slow outliers (> 1.45x fastest + 8m) unless they uniquely offer 0 transfers, least walking, or lowest fare
            let isUniqueDirect = cand.transferCount == 0 && !surviving.contains(where: { !$0.legs.isEmpty && $0.transferCount == 0 })
            let isUniqueLeastWalk = cand.totalWalkMeters <= minWalk + 30
            let isUniqueCheapest = cand.totalEstimatedFareHKD <= minFare + 0.2
            let maxReasonableMins = Int(Double(fastestMins) * 1.45) + 8

            if cand.totalMinutes > maxReasonableMins && !isUniqueDirect && !isUniqueLeastWalk && !isUniqueCheapest && !surviving.isEmpty {
                continue
            }

            surviving.append(cand)
            if surviving.count >= 6 { break }
        }

        // Assign clear human commuter reasoning badges to each surviving itinerary
        var usedFastestTag = false
        var usedDirectTag = false
        var usedLeastWalkTag = false
        var usedCheapestTag = false

        return surviving.map { item in
            var copy = item
            if copy.legs.isEmpty {
                copy.recommendationReason = LocalizationHelper.text(en: "🚶 Direct Walk", tc: "🚶 直接步行")
                return copy
            }

            let isAllRail = copy.legs.allSatisfy { $0.busOperator == .mtr || $0.busOperator == .lrt }
            if !usedFastestTag && copy.totalMinutes == fastestMins {
                usedFastestTag = true
                if copy.transferCount == 0 {
                    usedDirectTag = true
                    copy.recommendationReason = LocalizationHelper.text(en: "⚡️ Fastest & Direct", tc: "⚡️ 最快一程直達")
                } else {
                    copy.recommendationReason = LocalizationHelper.text(en: "⚡️ Fastest Overall", tc: "⚡️ 最快到達")
                }
            } else if copy.transferCount == 0 && !usedDirectTag {
                usedDirectTag = true
                copy.recommendationReason = isAllRail
                    ? LocalizationHelper.text(en: "🚇 Direct MTR • Traffic-Proof", tc: "🚇 港鐵直達 • 免塞車")
                    : LocalizationHelper.text(en: "🎯 Direct • No Transfer", tc: "🎯 一程直達 • 免轉車")
            } else if isAllRail {
                copy.recommendationReason = LocalizationHelper.text(en: "🚇 Traffic-Proof Rail", tc: "🚇 全程鐵路 • 準時免塞車")
            } else if !usedLeastWalkTag && copy.totalWalkMeters <= minWalk + 35 {
                usedLeastWalkTag = true
                copy.recommendationReason = LocalizationHelper.text(en: "🚶 Least Walking", tc: "🚶 最少步行")
            } else if !usedCheapestTag && copy.totalEstimatedFareHKD <= minFare + 0.2 {
                usedCheapestTag = true
                copy.recommendationReason = LocalizationHelper.text(en: "💰 Best Value Fare", tc: "💰 最平車費")
            } else if copy.transferCount == 0 {
                copy.recommendationReason = LocalizationHelper.text(en: "🎯 Direct Alternative", tc: "🎯 直達備選路線")
            } else {
                copy.recommendationReason = LocalizationHelper.text(en: "🔄 High-Freq Interchange", tc: "🔄 順路轉乘備選")
            }
            return copy
        }
    }

    // MARK: - Octopus Fare Estimation (HK Accurate)

    nonisolated static func airportExpressFareHKD(from: String, to: String) -> Double {
        let pair = Set([from, to])
        if pair == Set(["HOK", "AIR"]) || pair == Set(["HOK", "AWE"]) { return 110.0 }
        if pair == Set(["KOW", "AIR"]) || pair == Set(["KOW", "AWE"]) { return 100.0 }
        if pair == Set(["TSY", "AIR"]) || pair == Set(["TSY", "AWE"]) { return 65.0 }
        if pair == Set(["HOK", "TSY"]) { return 65.0 }
        if pair == Set(["KOW", "TSY"]) { return 55.0 }
        if pair == Set(["HOK", "KOW"]) { return 12.0 }
        if pair == Set(["AIR", "AWE"]) { return 6.0 }
        return 110.0
    }

    nonisolated static func estimateMTRSingleJourneyFareHKD(from: BusStop, to: BusStop, routeCode: String) -> Double {
        if routeCode == "AEL" {
            return airportExpressFareHKD(from: from.stopId, to: to.stopId)
        }
        let distKm = from.location.distance(from: to.location) / 1000.0
        let base = 4.9 + distKm * 0.72
        return (min(56.0, max(4.9, base)) * 10).rounded() / 10.0
    }

    nonisolated static func estimateLegFareHKD(
        busOperator: BusOperator,
        routeMeta: BusRoute?,
        boardingStop: BusStop,
        alightingStop: BusStop,
        hops: Int
    ) -> Double {
        if let known = routeMeta?.fullFareHKD, known > 0 {
            // Apply realistic sectional fare estimate for short hops on long-haul bus routes
            if (busOperator == .kmb || busOperator == .citybus || busOperator == .nlb) && known > 12.0 && hops <= 4 {
                return (max(5.2, known * 0.65) * 10).rounded() / 10.0
            }
            return known
        }
        let distKm = boardingStop.location.distance(from: alightingStop.location) / 1000.0
        switch busOperator {
        case .mtr:
            return estimateMTRSingleJourneyFareHKD(
                from: boardingStop,
                to: alightingStop,
                routeCode: routeMeta?.routeCode ?? ""
            )
        case .lrt:
            if hops <= 2 { return 5.2 }
            if hops <= 6 { return 6.2 }
            if hops <= 10 { return 7.0 }
            return 7.9
        case .tram:
            return TramDirectory.adultFareHKD
        case .ferry:
            return (min(30.0, max(5.0, 5.0 + distKm * 1.1)) * 10).rounded() / 10.0
        case .gmb:
            return (min(14.5, max(4.5, 4.5 + distKm * 0.8)) * 10).rounded() / 10.0
        case .kmb, .citybus, .nlb:
            return (min(24.0, max(5.2, 5.2 + distKm * 0.75)) * 10).rounded() / 10.0
        }
    }

    nonisolated static func estimateTotalItineraryFareHKD(legs: [TripLeg]) -> Double {
        guard !legs.isEmpty else { return 0 }
        var total = 0.0
        var idx = 0
        while idx < legs.count {
            let leg = legs[idx]

            // Collapse consecutive paid-area MTR legs into ONE unified MTR Octopus journey fare
            if leg.busOperator == .mtr && leg.routeCode != "AEL" {
                var endIdx = idx
                while endIdx + 1 < legs.count
                    && legs[endIdx + 1].busOperator == .mtr
                    && legs[endIdx + 1].routeCode != "AEL"
                    && legs[endIdx].alightingStop.id == legs[endIdx + 1].boardingStop.id {
                    endIdx += 1
                }
                if endIdx > idx {
                    total += estimateMTRSingleJourneyFareHKD(
                        from: leg.boardingStop,
                        to: legs[endIdx].alightingStop,
                        routeCode: leg.routeCode
                    )
                    idx = endIdx + 1
                    continue
                }
            }

            let legFare = leg.estimatedFareHKD ?? 0
            if idx > 0 {
                let prev = legs[idx - 1]
                // Official MTR <-> Light Rail free interchange (capped at LRT fare)
                if (prev.busOperator == .mtr && leg.busOperator == .lrt) || (prev.busOperator == .lrt && leg.busOperator == .mtr) {
                    total += max(0, legFare - 5.2)
                    idx += 1
                    continue
                }
            }
            total += legFare
            idx += 1
        }
        return (total * 10).rounded() / 10.0
    }

    private nonisolated static func operatorFromRouteId(_ routeId: String) -> BusOperator {
        if routeId.hasPrefix("MTR:") { return .mtr }
        if routeId.hasPrefix("LRT:") { return .lrt }
        if routeId.hasPrefix("CTB:") { return .citybus }
        if routeId.hasPrefix("GMB:") { return .gmb }
        if routeId.hasPrefix("NLB:") { return .nlb }
        if routeId.hasPrefix("TRAM:") { return .tram }
        if routeId.hasPrefix("FERRY:") { return .ferry }
        return .kmb
    }

    /// Populates direction-aware MTR best-carriage (`最佳車廂`) & nearest-exit (`出口`) guidance on every MTR leg.
    nonisolated static func enrichMTRExitsAndCarriages(legs: [TripLeg], destinationCoordinate: CLLocationCoordinate2D) -> [TripLeg] {
        var result = legs
        for idx in 0..<result.count {
            guard result[idx].busOperator == .mtr else { continue }
            let nextLeg = (idx + 1 < result.count) ? result[idx + 1] : nil
            if let advice = MTRExitAndCarriageDirectory.recommend(
                lineCode: result[idx].routeCode,
                boardingStationCode: result[idx].boardingStop.stopId,
                alightingStationCode: result[idx].alightingStop.stopId,
                nextLeg: nextLeg,
                destinationCoordinate: destinationCoordinate
            ) {
                result[idx].mtrCarriageAdvice = advice
                result[idx].mtrRecommendedExit = advice.exitInfo
            }
        }
        return result
    }

    private nonisolated static func routeCodeKey(routeId: String, routesById: [String: BusRoute]) -> String {
        let op = operatorFromRouteId(routeId)
        let code = routesById[routeId]?.routeCode ?? routeId.split(separator: ":").dropFirst().first.map(String.init) ?? routeId
        return "\(op.rawValue):\(code)"
    }

    // MARK: - Self-Fact-Checking & Reachability Verification

    /// Direction-aware ETA matching shared by `TripPlannerService` and `TripNavigationManager`
    /// so wrong-direction MTR/LRT/bus trains are NEVER counted as catchable arrivals!
    public nonisolated static func matchesLegDirection(eta: BusETA, leg: TripLeg) -> Bool {
        guard eta.busOperator == leg.busOperator,
              eta.route.caseInsensitiveCompare(leg.routeCode) == .orderedSame,
              eta.etaDate != nil else {
            return false
        }

        switch leg.busOperator {
        case .mtr:
            guard !eta.direction.isEmpty else { return false }
            let expectedUp = MTRExitAndCarriageDirectory.determineIsMovingUp(
                lineCode: leg.routeCode,
                from: leg.boardingStop.stopId,
                to: leg.alightingStop.stopId
            )
            let expectedDir = expectedUp ? "UP" : "DOWN"
            return eta.direction.uppercased() == expectedDir

        case .lrt:
            if LightRailDirectory.isCircular(route: leg.routeCode) {
                return !eta.destinationEN.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || !eta.destinationTC.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            let expected: (en: String, tc: String)?
            if !leg.terminusEN.isEmpty || !leg.terminusTC.isEmpty {
                expected = (leg.terminusEN, leg.terminusTC)
            } else {
                expected = LightRailDirectory.terminus(route: leg.routeCode, direction: leg.direction)
            }
            guard let expected else { return false }

            let normalize: (String) -> String = { raw in
                raw.lowercased()
                    .replacingOccurrences(of: "(circular)", with: "")
                    .replacingOccurrences(of: "(循環線)", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let expEN = normalize(expected.en)
            let expTC = normalize(expected.tc)
            let etaEN = normalize(eta.destinationEN)
            let etaTC = normalize(eta.destinationTC)

            let enMatch = !expEN.isEmpty && !etaEN.isEmpty && (etaEN.contains(expEN) || expEN.contains(etaEN))
            let tcMatch = !expTC.isEmpty && !etaTC.isEmpty && (etaTC.contains(expTC) || expTC.contains(etaTC))
            return enMatch || tcMatch

        case .gmb, .nlb:
            if !leg.direction.isEmpty && !eta.direction.isEmpty {
                return leg.direction.caseInsensitiveCompare(eta.direction) == .orderedSame
            }
            return true

        case .kmb, .citybus, .tram, .ferry:
            if !leg.direction.isEmpty && !eta.direction.isEmpty {
                let norm: (String) -> String = { raw in
                    let up = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    if up == "O" || up == "OUTBOUND" { return "O" }
                    if up == "I" || up == "INBOUND" { return "I" }
                    return up
                }
                return norm(leg.direction) == norm(eta.direction)
            }
            return true
        }
    }

    private func verifyAndEnrichItinerary(_ itinerary: TripItinerary, routesById: [String: BusRoute]) async -> TripItinerary {
        var copy = itinerary
        if copy.legs.isEmpty {
            if let walk = await walkingEstimate(from: copy.originCoordinate, to: copy.destinationCoordinate) {
                copy.initialWalkMeters = walk.meters
                copy.initialWalkMinutes = walk.minutes
                copy.initialWalkPath = walk.path
                copy.totalMinutes = walk.minutes
            }
            return copy
        }

        var badges = copy.verificationBadges
        badges.append(LocalizationHelper.text(en: "Sequence verified", tc: "已核實方向及站序"))

        // 1. Real footpath walking times & street polylines via MKDirections
        if let firstStop = copy.legs.first?.boardingStop,
           let lastStop = copy.legs.last?.alightingStop {
            let originCoord = copy.originCoordinate
            let destCoord = copy.destinationCoordinate
            async let initWalk = walkingEstimate(from: originCoord, to: firstStop.coordinate)
            async let endWalk = walkingEstimate(from: lastStop.coordinate, to: destCoord)
            let (w1, w2) = await (initWalk, endWalk)

            if let w1 {
                let delta = w1.minutes - copy.initialWalkMinutes
                copy.initialWalkMeters = w1.meters
                copy.initialWalkMinutes = w1.minutes
                copy.initialWalkPath = w1.path
                copy.totalMinutes = max(1, copy.totalMinutes + delta)
            }
            if let w2 {
                let delta = w2.minutes - copy.finalWalkMinutes
                copy.finalWalkMeters = w2.meters
                copy.finalWalkMinutes = w2.minutes
                copy.finalWalkPath = w2.path
                copy.totalMinutes = max(1, copy.totalMinutes + delta)
            }
        }

        if copy.legs.count > 1 {
            var transferPaths: [[RoutePoint]] = Array(repeating: [], count: copy.legs.count - 1)
            for i in 0..<(copy.legs.count - 1) {
                if let walk = await walkingEstimate(
                    from: copy.legs[i].alightingStop.coordinate,
                    to: copy.legs[i + 1].boardingStop.coordinate
                ) {
                    transferPaths[i] = walk.path
                    if i < copy.transferWalkMeters.count {
                        copy.transferWalkMeters[i] = walk.meters
                    }
                }
            }
            copy.transferWalkPaths = transferPaths
        }

        // 2. Fetch live ETAs across ALL legs (Leg 1..4) in parallel and verify reachability
        let legCount = copy.legs.count
        var etasByLegIndex: [Int: [BusETA]] = [:]
        await withTaskGroup(of: (Int, [BusETA]).self) { group in
            for idx in 0..<legCount {
                let leg = copy.legs[idx]
                group.addTask {
                    let fetched = (try? await BusAPIService.shared.fetchETAs(for: leg.boardingStop)) ?? []
                    let filtered = fetched.filter { Self.matchesLegDirection(eta: $0, leg: leg) }
                    return (idx, filtered)
                }
            }
            for await (idx, list) in group {
                etasByLegIndex[idx] = list
            }
        }

        var elapsedMinutes = copy.initialWalkMinutes
        var verifiedLegCount = 0
        var missingLiveLegs: [String] = []

        for idx in 0..<legCount {
            if idx > 0 {
                let transferWalkMeters = (idx - 1) < copy.transferWalkMeters.count ? copy.transferWalkMeters[idx - 1] : 0
                let transferWalkMins = transferWalkMeters > 20 ? max(1, Int(ceil(transferWalkMeters / 75.0))) : 0
                // Inside-station MTR transfer buffer (~2m)
                let paidAreaTransfer = (copy.legs[idx - 1].busOperator == .mtr && copy.legs[idx].busOperator == .mtr && transferWalkMeters <= 20) ? 2 : 0
                elapsedMinutes += transferWalkMins + paidAreaTransfer
            }

            let leg = copy.legs[idx]
            let routeETAs = etasByLegIndex[idx] ?? []

            let reachable = routeETAs.first { eta in
                (eta.minutesRemaining() ?? -1) >= elapsedMinutes
            }

            if let caught = reachable, let departureFromNow = caught.minutesRemaining() {
                copy.legs[idx].liveWaitMinutes = departureFromNow
                copy.legs[idx].nextDepartureDate = caught.etaDate
                elapsedMinutes = departureFromNow + leg.estimatedRideMinutes
                verifiedLegCount += 1

                if idx == 0, let earliest = routeETAs.first, let earliestMins = earliest.minutesRemaining(), earliestMins < copy.initialWalkMinutes {
                    badges.append(
                        LocalizationHelper.text(
                            en: "Leg 1: Catching \(departureFromNow)m (\(earliestMins)m too soon)",
                            tc: "第1程：趕搭 \(departureFromNow)分鐘班次（\(earliestMins)分鐘班次趕不及）"
                        )
                    )
                } else {
                    badges.append(
                        LocalizationHelper.text(
                            en: "Leg \(idx + 1) (\(leg.routeCode)): \(departureFromNow)m",
                            tc: "第\(idx + 1)程 (\(leg.routeCode))：\(departureFromNow)分鐘"
                        )
                    )
                }
            } else {
                let arrivalAtBoard = elapsedMinutes
                let fallbackWait = (leg.busOperator == .mtr || leg.busOperator == .lrt) ? 3 : 5
                elapsedMinutes += fallbackWait + leg.estimatedRideMinutes
                if routeETAs.isEmpty && leg.busOperator != .mtr && leg.busOperator != .lrt && arrivalAtBoard <= 45 {
                    missingLiveLegs.append(leg.routeCode)
                }
            }
        }

        copy.totalMinutes = elapsedMinutes + copy.finalWalkMinutes
        copy.isLiveVerified = verifiedLegCount > 0
        if !missingLiveLegs.isEmpty {
            copy.missingETANote = LocalizationHelper.text(
                en: "No live ETA right now for: \(missingLiveLegs.joined(separator: ", "))",
                tc: "現時暫無實時班次：\(missingLiveLegs.joined(separator: "、"))"
            )
            if copy.warningNote == nil {
                copy.warningNote = copy.missingETANote
            }
        }

        copy.verificationBadges = badges
        return copy
    }

    private func walkingEstimate(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async -> (meters: Double, minutes: Int, path: [RoutePoint])? {
        let fromLoc = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let toLoc = CLLocation(latitude: to.latitude, longitude: to.longitude)
        if fromLoc.distance(from: toLoc) < 12 {
            return (0, 0, [])
        }
        let req = MKDirections.Request()
        req.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        req.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        req.transportType = .walking
        guard let res = try? await MKDirections(request: req).calculate(),
              let route = res.routes.first else {
            return nil
        }
        let pointCount = route.polyline.pointCount
        let mapPoints = route.polyline.points()
        var coords: [RoutePoint] = []
        coords.reserveCapacity(pointCount)
        for i in 0..<pointCount {
            coords.append(RoutePoint(coordinate: mapPoints[i].coordinate))
        }
        return (route.distance, max(1, Int(ceil(route.expectedTravelTime / 60.0))), coords)
    }
}
