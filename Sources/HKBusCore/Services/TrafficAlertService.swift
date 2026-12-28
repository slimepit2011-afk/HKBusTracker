import Foundation

/// Parses Hong Kong Transport Department Special Traffic News XML (`trafficnews.xml`).
public final class TrafficAlertXMLParser: NSObject, XMLParserDelegate {
    private var currentElement: String = ""
    private var currentText: String = ""
    private var inMessage = false
    private var fields: [String: String] = [:]
    public private(set) var alerts: [TrafficAlert] = []

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Hong_Kong")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()

    public static func parse(data: Data) -> [TrafficAlert]? {
        let handler = TrafficAlertXMLParser()
        let parser = XMLParser(data: data)
        parser.delegate = handler
        guard parser.parse(), parser.parserError == nil else {
            return nil
        }
        return handler.alerts
    }

    public func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "message" {
            inMessage = true
            fields = [:]
        }
        currentElement = elementName
        currentText = ""
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inMessage {
            currentText.append(string)
        }
    }

    public func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard inMessage else { return }
        if elementName == "message" {
            inMessage = false
            if let alert = Self.buildAlert(from: fields) {
                alerts.append(alert)
            }
            fields = [:]
        } else {
            fields[elementName] = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private static func buildAlert(from f: [String: String]) -> TrafficAlert? {
        let id = f["ID"] ?? f["INCIDENT_NUMBER"] ?? ""
        guard !id.isEmpty else { return nil }

        let statusEN = f["INCIDENT_STATUS_EN"] ?? ""
        let headingEN = f["INCIDENT_HEADING_EN"] ?? ""
        let headingCN = f["INCIDENT_HEADING_CN"] ?? ""
        let detailEN = f["INCIDENT_DETAIL_EN"] ?? ""
        let detailCN = f["INCIDENT_DETAIL_CN"] ?? ""
        let locationEN = f["LOCATION_EN"] ?? ""
        let locationCN = f["LOCATION_CN"] ?? ""
        let directionEN = f["DIRECTION_EN"] ?? ""
        let directionCN = f["DIRECTION_CN"] ?? ""
        let contentEN = f["CONTENT_EN"] ?? ""
        let contentCN = f["CONTENT_CN"] ?? ""
        let statusCN = f["INCIDENT_STATUS_CN"] ?? ""
        let date = f["ANNOUNCEMENT_DATE"].flatMap { dateFormatter.date(from: $0) }
        let lat = f["LATITUDE"].flatMap(Double.init)
        let lon = f["LONGITUDE"].flatMap(Double.init)

        // Skip resolved/cancelled incidents
        let combinedStatus = "\(statusEN) \(contentEN)".lowercased()
        if combinedStatus.contains("re-opened") || combinedStatus.contains("reopened") || statusEN.uppercased() == "CANCELLED" {
            return nil
        }

        let fullTextEN = "\(headingEN) \(detailEN) \(locationEN) \(contentEN)"
        let fullTextCN = "\(headingCN) \(detailCN) \(locationCN) \(contentCN)"

        let mtrLines = extractMTRLines(en: fullTextEN, cn: fullTextCN)
        let routes = extractRouteCodes(en: fullTextEN, cn: fullTextCN)
        let corridors = extractCorridors(en: fullTextEN, cn: fullTextCN)
        let severity = classifySeverity(en: fullTextEN, cn: fullTextCN, mtrLines: mtrLines)

        return TrafficAlert(
            id: id,
            incidentNumber: f["INCIDENT_NUMBER"] ?? id,
            headingEN: headingEN,
            headingCN: headingCN,
            detailEN: detailEN,
            detailCN: detailCN,
            locationEN: locationEN,
            locationCN: locationCN,
            directionEN: directionEN,
            directionCN: directionCN,
            contentEN: contentEN,
            contentCN: contentCN,
            statusEN: statusEN,
            statusCN: statusCN,
            announcementDate: date,
            latitude: lat,
            longitude: lon,
            affectedMTRLines: mtrLines,
            affectedRoutes: routes,
            affectedCorridors: corridors,
            severity: severity
        )
    }

    private static func extractMTRLines(en: String, cn: String) -> [String] {
        let lower = en.lowercased()
        var found: [String] = []
        for (code, names) in MTRStationDirectory.lineNames {
            if lower.contains(names.en.lowercased()) || cn.contains(names.tc) {
                found.append(code)
            }
        }
        return found.sorted()
    }

    private static func extractRouteCodes(en: String, cn: String) -> [String] {
        var found = Set<String>()
        // Capture full comma/and-separated lists after "route(s)" or "路線" (e.g. "routes 101, 104 and 968")
        let blockPatterns = [
            #"(?:route|routes|bus|kmb|ctb)\s*(?:nos?\.?\s*)?([A-Z0-9,\s&/]+(?:and\s+[A-Z0-9]+)?)"#,
            #"路線\s*([A-Z0-9、，及與/\s]+)"#
        ]
        let codeRegex = try? NSRegularExpression(pattern: #"\b([A-Z]{0,2}\d{1,3}[A-Z]{0,2})\b"#, options: [.caseInsensitive])
        for pattern in blockPatterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let target = pattern.contains("路線") ? cn : en
            let nsRange = NSRange(target.startIndex..<target.endIndex, in: target)
            for match in regex.matches(in: target, range: nsRange) where match.numberOfRanges >= 2 {
                if let range = Range(match.range(at: 1), in: target) {
                    let snippet = String(target[range])
                    if let codeRegex {
                        let sRange = NSRange(snippet.startIndex..<snippet.endIndex, in: snippet)
                        for m in codeRegex.matches(in: snippet, range: sRange) {
                            if let cr = Range(m.range(at: 1), in: snippet) {
                                let code = String(snippet[cr]).uppercased()
                                if code.rangeOfCharacter(from: .decimalDigits) != nil {
                                    found.insert(code)
                                }
                            }
                        }
                    }
                }
            }
        }
        return Array(found).sorted()
    }

    private static let corridorKeywords: [(id: String, en: [String], cn: [String])] = [
        ("CHT", ["cross harbour tunnel", "cross-harbour tunnel"], ["紅磡海底隧道", "紅隧"]),
        ("EHC", ["eastern harbour crossing"], ["東區海底隧道", "東隧"]),
        ("WHC", ["western harbour crossing"], ["西區海底隧道", "西隧"]),
        ("LRTUN", ["lion rock tunnel"], ["獅子山隧道", "獅隧"]),
        ("TCTUN", ["tate's cairn tunnel"], ["大老山隧道"]),
        ("TOLO", ["tolo highway"], ["吐露港公路"]),
        ("FANLING", ["fanling highway"], ["粉嶺公路"]),
        ("TSINGMA", ["tsing ma bridge", "lantau link"], ["青馬大橋", "青嶼幹線"]),
        ("TUENMUN", ["tuen mun road"], ["屯門公路"]),
        ("TSINGYI", ["tsing sha highway", "tai lam tunnel"], ["青沙公路", "大欖隧道"]),
        ("KWTBYP", ["kwun tong bypass"], ["觀塘繞道"]),
        ("ISLAND_EC", ["island eastern corridor"], ["東區走廊"]),
        ("NATHAN", ["nathan road"], ["彌敦道"])
    ]

    private static func extractCorridors(en: String, cn: String) -> [String] {
        let lower = en.lowercased()
        var found: [String] = []
        for item in corridorKeywords {
            if item.en.contains(where: { lower.contains($0) }) || item.cn.contains(where: { cn.contains($0) }) {
                found.append(item.id)
            }
        }
        return found
    }

    private static func classifySeverity(en: String, cn: String, mtrLines: [String]) -> TrafficAlert.Severity {
        let lower = en.lowercased()
        if !mtrLines.isEmpty && (lower.contains("suspend") || lower.contains("delay") || cn.contains("暫停") || cn.contains("延誤")) {
            return .high
        }
        if lower.contains("all lanes") || lower.contains("closed to all traffic") || lower.contains("flood") || lower.contains("typhoon") || lower.contains("black rainstorm") || cn.contains("全線封閉") || cn.contains("水浸") {
            return .high
        }
        if lower.contains("part of the lanes") || lower.contains("accident") || lower.contains("diverted") || lower.contains("breakdown") || cn.contains("交通意外") || cn.contains("部份行車線") || cn.contains("改道") {
            return .medium
        }
        return .low
    }
}

/// Polls Hong Kong Transport Department Special Traffic News XML every 3 minutes
/// and exposes route/MTR-line disruption matching for both UI badges and RAPTOR routing.
@MainActor
public final class TrafficAlertService: ObservableObject {
    public static let shared = TrafficAlertService()

    @Published public private(set) var alerts: [TrafficAlert] = []
    @Published public private(set) var lastUpdated: Date?
    @Published public private(set) var isRefreshing: Bool = false

    private let feedURL = URL(string: "https://www.td.gov.hk/en/special_news/trafficnews.xml")!
    private var pollingTask: Task<Void, Never>?

    public init() {}

    public func startMonitoring() {
        guard pollingTask == nil else { return }
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: 180_000_000_000) // 3 min
            }
        }
    }

    public func stopMonitoring() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    public func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }
        var req = URLRequest(url: feedURL)
        req.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return
        }
        // Only replace live alerts if XML parsed cleanly — never wipe safety info on a malformed HTTP 200 page!
        guard let parsed = TrafficAlertXMLParser.parse(data: data) else {
            return
        }
        alerts = parsed
        lastUpdated = Date()
        SharedWidgetStore.shared.updateAlertCount(parsed.count)
    }

    public func alertsAffecting(routeCode: String, busOperator: BusOperator) -> [TrafficAlert] {
        Self.alertsAffecting(routeCode: routeCode, busOperator: busOperator, in: alerts)
    }

    public nonisolated static func alertsAffecting(routeCode: String, busOperator: BusOperator, in alerts: [TrafficAlert]) -> [TrafficAlert] {
        guard !alerts.isEmpty else { return [] }
        let upper = routeCode.uppercased()
        return alerts.filter { alert in
            if busOperator == .mtr {
                return alert.affectedMTRLines.contains(upper)
            }
            if busOperator == .kmb || busOperator == .citybus || busOperator == .nlb {
                if alert.affectedRoutes.contains(upper) {
                    return true
                }
                // Match cross-harbour / major tunnel corridors against route families
                if let num = Int(upper.prefix(while: \.isNumber)) {
                    if alert.affectedCorridors.contains("CHT") && (101...182).contains(num) { return true }
                    if alert.affectedCorridors.contains("EHC") && (601...694).contains(num) { return true }
                    if alert.affectedCorridors.contains("WHC") && (900...999).contains(num) { return true }
                    if alert.affectedCorridors.contains("TOLO") && ((72...75).contains(num) || (270...279).contains(num)) { return true }
                }
            }
            return false
        }
    }

    /// Detects whether a transit leg likely passes near a disrupted TD corridor (used by RAPTOR & UI).
    public nonisolated static func matchingAlerts(forLegRouteCode routeCode: String, busOperator: BusOperator, stopNames: [String], in alerts: [TrafficAlert]) -> [TrafficAlert] {
        guard !alerts.isEmpty else { return [] }
        let direct = alertsAffecting(routeCode: routeCode, busOperator: busOperator, in: alerts)
        if !direct.isEmpty { return direct }

        guard !busOperator.isRailOrWater else { return [] }
        let joinedStops = stopNames.joined(separator: " ").lowercased()
        return alerts.filter { alert in
            if !alert.locationEN.isEmpty && alert.locationEN.count >= 6 {
                if joinedStops.contains(alert.locationEN.lowercased()) { return true }
            }
            if !alert.locationCN.isEmpty && alert.locationCN.count >= 3 {
                if joinedStops.contains(alert.locationCN) { return true }
            }
            return false
        }
    }
}
