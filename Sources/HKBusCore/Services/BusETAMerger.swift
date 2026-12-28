import Foundation

/// A unified route departure group at a bus stop or rail station.
/// For joint-operated Hong Kong routes (`聯營線`, e.g., KMB + Citybus `101`, `104`, `968`, `E21`),
/// departures from both operators are merged chronologically into one timeline while preserving
/// each individual arrival's true `busOperator`.
public struct MergedETAGroup: Identifiable, Sendable {
    public let id: String
    public let route: String
    public let operators: [BusOperator]
    public let destinationEN: String
    public let destinationTC: String
    public let departures: [BusETA]

    public var isJointOperated: Bool {
        operators.count > 1
    }

    public var firstETA: BusETA {
        departures[0]
    }

    public var subsequentETAs: [BusETA] {
        Array(departures.dropFirst())
    }

    public var primaryOperator: BusOperator {
        firstETA.busOperator
    }

    public var localizedDestination: String {
        if LocalizationHelper.isTraditionalChinese, !destinationTC.trimmingCharacters(in: .whitespaces).isEmpty {
            return destinationTC
        }
        return destinationEN.isEmpty ? destinationTC : destinationEN
    }
}

/// Merges live ETAs from joint-operated KMB & Citybus routes (`聯營線`) into unified timelines.
public enum BusETAMerger {
    /// Groups ETAs by route & direction, merging KMB + Citybus entries sharing the same route number
    /// and compatible direction/destination at combined stops.
    public static func mergeGroups(from etas: [BusETA], pinnedRouteKeys: Set<String> = []) -> [MergedETAGroup] {
        // Group raw ETAs into buckets. For KMB/Citybus, first key by normalized route code so joint routes can pair up.
        var order: [String] = []
        var buckets: [String: [BusETA]] = [:]

        for eta in etas {
            let bucketKey: String
            if eta.busOperator == .kmb || eta.busOperator == .citybus {
                let normRoute = eta.route.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let normDir = normalizeBusDirection(eta.direction)
                let normDest = normalizeDestination(eta.destinationEN.isEmpty ? eta.destinationTC : eta.destinationEN)
                // Include normalized destination so different short-working termini never merge & mislabel each other,
                // while true joint routes (e.g. KMB "KENNEDY TOWN" & CTB "Kennedy Town") share the exact same key!
                bucketKey = "JOINT_BUS:\(normRoute):\(normDir):\(normDest)"
            } else {
                let dest = eta.localizedDestination.trimmingCharacters(in: .whitespacesAndNewlines)
                bucketKey = "\(eta.busOperator.rawValue):\(eta.route):\(eta.direction):\(dest)"
            }

            if buckets[bucketKey] == nil {
                order.append(bucketKey)
                buckets[bucketKey] = [eta]
            } else {
                buckets[bucketKey]?.append(eta)
            }
        }

        // Second pass: pair KMB & Citybus entries sharing the same route whose normalized EN/TC destinations overlap
        // (e.g. one side provides TC "堅尼地城" only while the other provides EN "Kennedy Town" or inverted O/I flag).
        var finalOrder: [String] = []
        var finalBuckets: [String: [BusETA]] = [:]
        var mergedKeys = Set<String>()

        for key in order {
            if mergedKeys.contains(key) { continue }
            guard var items = buckets[key] else { continue }

            if key.hasPrefix("JOINT_BUS:") {
                let parts = key.split(separator: ":")
                if parts.count >= 2 {
                    let routePrefix = "JOINT_BUS:\(parts[1]):"
                    for otherKey in order where otherKey != key && !mergedKeys.contains(otherKey) && otherKey.hasPrefix(routePrefix) {
                        guard let otherItems = buckets[otherKey] else { continue }
                        let opsA = Set(items.map(\.busOperator))
                        let opsB = Set(otherItems.map(\.busOperator))
                        // Only merge KMB <-> CTB when destinations actually match (never merge opposite termini!)
                        if opsA.isDisjoint(with: opsB), destinationsCompatible(items, otherItems) {
                            items.append(contentsOf: otherItems)
                            mergedKeys.insert(otherKey)
                        }
                    }
                }
            }

            finalOrder.append(key)
            finalBuckets[key] = items
        }

        let groups: [MergedETAGroup] = finalOrder.compactMap { key in
            guard let rawList = finalBuckets[key], !rawList.isEmpty else { return nil }
            let sorted = sortAndDedupe(rawList)
            guard let lead = sorted.first else { return nil }

            // Collect distinct operators in deterministic display order (KMB before Citybus)
            var ops: [BusOperator] = []
            for op in [BusOperator.kmb, .citybus, .gmb, .nlb, .mtr, .lrt, .tram, .ferry] {
                if sorted.contains(where: { $0.busOperator == op }) {
                    ops.append(op)
                }
            }

            // Pick best non-empty EN & TC destination across both operators
            let bestEN = sorted.map(\.destinationEN).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? lead.destinationEN
            let bestTC = sorted.map(\.destinationTC).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? lead.destinationTC

            return MergedETAGroup(
                id: key,
                route: lead.route,
                operators: ops,
                destinationEN: bestEN,
                destinationTC: bestTC,
                departures: sorted
            )
        }

        return groups.sorted { lhs, rhs in
            let lPinned = lhs.operators.contains { pinnedRouteKeys.contains("\($0.rawValue):\(lhs.route)") }
            let rPinned = rhs.operators.contains { pinnedRouteKeys.contains("\($0.rawValue):\(rhs.route)") }
            if lPinned != rPinned { return lPinned }

            switch (lhs.firstETA.etaDate, rhs.firstETA.etaDate) {
            case let (l?, r?):
                if l != r { return l < r }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }
            return lhs.route.localizedStandardCompare(rhs.route) == .orderedAscending
        }
    }

    private static func normalizeBusDirection(_ raw: String) -> String {
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if upper == "O" || upper.hasPrefix("OUT") { return "O" }
        if upper == "I" || upper.hasPrefix("IN") { return "I" }
        return upper
    }

    private static func destinationsCompatible(_ lhs: [BusETA], _ rhs: [BusETA]) -> Bool {
        let lEN = lhs.map { normalizeDestination($0.destinationEN) }.filter { !$0.isEmpty }
        let rEN = rhs.map { normalizeDestination($0.destinationEN) }.filter { !$0.isEmpty }
        for a in lEN {
            for b in rEN where a == b || a.contains(b) || b.contains(a) {
                return true
            }
        }
        let lTC = lhs.map { normalizeDestination($0.destinationTC) }.filter { !$0.isEmpty }
        let rTC = rhs.map { normalizeDestination($0.destinationTC) }.filter { !$0.isEmpty }
        for a in lTC {
            for b in rTC where a == b || a.contains(b) || b.contains(a) {
                return true
            }
        }
        return false
    }

    private static func normalizeDestination(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "(circular)", with: "")
            .replacingOccurrences(of: "（循環線）", with: "")
            .replacingOccurrences(of: " ", with: "")
    }

    /// Chronologically sorts departures (`nil` last) and removes near-duplicate timestamps from the same operator (≤30s).
    private static func sortAndDedupe(_ items: [BusETA]) -> [BusETA] {
        let sorted = items.sorted { lhs, rhs in
            switch (lhs.etaDate, rhs.etaDate) {
            case let (l?, r?):
                if l != r { return l < r }
                return lhs.etaSequence < rhs.etaSequence
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return lhs.etaSequence < rhs.etaSequence
            }
        }

        var result: [BusETA] = []
        result.reserveCapacity(sorted.count)
        for eta in sorted {
            if let date = eta.etaDate {
                // Tighten dedupe to 15s so bunched buses arriving in the same minute are preserved!
                let isDup = result.contains { existing in
                    existing.busOperator == eta.busOperator
                        && existing.etaDate.map { abs($0.timeIntervalSince(date)) <= 15 } == true
                }
                if isDup { continue }
            }
            result.append(eta)
        }
        return result
    }
}
