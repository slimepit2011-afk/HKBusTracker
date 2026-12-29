import Foundation
import MapKit
import XCTest
@testable import HKBusCore

final class HKBusCoreTests: XCTestCase {

    func testDecodeKMBStopList() throws {
        let json = """
        {
          "type": "StopList",
          "version": "1.0",
          "data": [
            {
              "stop": "18492910339410B1",
              "name_en": "CHUK YUEN ESTATE BUS TERMINUS",
              "name_tc": "竹園邨總站",
              "lat": "22.345415",
              "long": "114.192640"
            }
          ]
        }
        """
        let decoded = try JSONDecoder().decode(KMBStopListResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.data.count, 1)

        let stop = try XCTUnwrap(decoded.data.first?.toBusStop(operator: .kmb))
        XCTAssertEqual(stop.id, "KMB:18492910339410B1")
        XCTAssertEqual(stop.nameTC, "竹園邨總站")
        XCTAssertEqual(stop.latitude, 22.345415, accuracy: 0.0001)
        XCTAssertEqual(stop.longitude, 114.192640, accuracy: 0.0001)
    }

    func testDecodeCitybusSingleStopAndBatchETA() throws {
        let stopJSON = """
        {
          "type": "Stop",
          "version": "2.0",
          "data": {
            "stop": "001028",
            "name_tc": "港澳碼頭, 干諾道中",
            "name_en": "Macao Ferry, Connaught Road Central",
            "lat": "22.287714882091",
            "long": "114.15133682053"
          }
        }
        """
        let decodedStop = try JSONDecoder().decode(CitybusSingleStopResponse.self, from: Data(stopJSON.utf8))
        let stop = try XCTUnwrap(decodedStop.data.toBusStop(operator: .citybus))
        XCTAssertEqual(stop.id, "CTB:001028")
        XCTAssertEqual(stop.busOperator, .citybus)

        let etaJSON = """
        {
          "type": "StopETA",
          "version": "1.0",
          "data": [
            {
              "co": "CTB",
              "route": "37B",
              "dir": "O",
              "seq": 20,
              "stop": "001028",
              "dest": "置富花園",
              "eta_seq": 1,
              "eta": "2026-11-25T19:21:00+08:00",
              "rmk": "原定班次"
            }
          ]
        }
        """
        let decodedETA = try JSONDecoder().decode(CitybusETAResponse.self, from: Data(etaJSON.utf8))
        let eta = try XCTUnwrap(decodedETA.data.first?.toBusETA(stopId: "001028", isTraditionalChinese: true))
        XCTAssertEqual(eta.route, "37B")
        XCTAssertEqual(eta.destinationTC, "置富花園")
        XCTAssertNotNil(eta.etaDate)
    }

    func testETACountdownCalculation() throws {
        let ref = try XCTUnwrap(ETADateParser.parse("2026-11-25T19:18:00+08:00"))
        let future = try XCTUnwrap(ETADateParser.parse("2026-11-25T19:21:30+08:00"))
        let arriving = try XCTUnwrap(ETADateParser.parse("2026-11-25T19:18:20+08:00"))

        let eta1 = BusETA(
            id: "1", busOperator: .kmb, route: "1", direction: "O",
            destinationEN: "STAR FERRY", destinationTC: "尖沙咀碼頭",
            etaDate: future, remarksEN: "", remarksTC: "", etaSequence: 1
        )
        XCTAssertEqual(eta1.minutesRemaining(from: ref), 3)

        let eta2 = BusETA(
            id: "2", busOperator: .kmb, route: "1", direction: "O",
            destinationEN: "STAR FERRY", destinationTC: "尖沙咀碼頭",
            etaDate: arriving, remarksEN: "", remarksTC: "", etaSequence: 1
        )
        XCTAssertEqual(eta2.minutesRemaining(from: ref), 0)
    }

    func testStopCacheFreshness() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HKBusCacheTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cache = StopCacheService(cacheDirectory: tempDir, ttl: 86_400)
        let sample = [
            BusStop(stopId: "1", busOperator: .kmb, nameEN: "A", nameTC: "甲", latitude: 22.3, longitude: 114.1)
        ]

        await cache.saveStops(sample, for: .kmb)
        let loaded = await cache.loadStops(for: .kmb)
        XCTAssertEqual(loaded?.stops.count, 1)
        XCTAssertEqual(loaded?.isFresh, true)
    }

    func testLightRailDirectoryAndScheduleParsing() throws {
        XCTAssertEqual(LightRailDirectory.stations.count, 68)
        XCTAssertNotNil(LightRailDirectory.byId["100"])

        let lrtJSON = """
        {
          "status": 1,
          "system_time": "2026-12-20 12:40:00",
          "platform_list": [
            {
              "platform_id": 1,
              "route_list": [
                {
                  "train_length": 2,
                  "arrival_departure": "A",
                  "dest_en": "Tin Yat",
                  "dest_ch": "天逸",
                  "time_en": "4 mins",
                  "time_ch": "4 分鐘",
                  "route_no": "751",
                  "stop": 0
                }
              ]
            }
          ]
        }
        """
        let res = try JSONDecoder().decode(LRTScheduleResponse.self, from: Data(lrtJSON.utf8))
        let now = Date()
        let train = try XCTUnwrap(res.platform_list?.first?.route_list?.first)
        let eta = try XCTUnwrap(train.toBusETA(stationId: "100", platformId: 1, sequence: 1, referenceNow: now))
        XCTAssertEqual(eta.busOperator, .lrt)
        XCTAssertEqual(eta.route, "751")
        XCTAssertEqual(eta.destinationTC, "天逸")
        XCTAssertTrue(eta.remarksEN.contains("2-car"))
        XCTAssertTrue(eta.remarksTC.contains("雙卡"))
        XCTAssertEqual(eta.minutesRemaining(from: now), 4)
    }

    @MainActor
    func testCommuteProfilePersistence() throws {
        let suiteName = "HKBusCommuteTest-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = CommuteProfileService(defaults: defaults)
        service.setHome(
            name: "Kai Tak",
            subtitle: "Kowloon",
            coordinate: CLLocationCoordinate2D(latitude: 22.3304, longitude: 114.1995)
        )
        service.recordRecent(
            name: "La Salle College",
            subtitle: "Kowloon Tong",
            coordinate: CLLocationCoordinate2D(latitude: 22.3282, longitude: 114.1846)
        )

        XCTAssertEqual(service.homePlace?.name, "Kai Tak")
        XCTAssertEqual(service.recentPlaces.count, 1)
        XCTAssertEqual(service.recentPlaces.first?.name, "La Salle College")
    }

    func testHKOWarningIconsAnd1DPTemperatureFormatting() throws {
        let cold = HKOWarningSignal(
            id: "WCOLD",
            nameEN: "Cold Weather Warning",
            nameTC: "寒冷天氣警告",
            iconResourceName: HKOWarningSignal.iconResource(forCode: "WCOLD")
        )
        XCTAssertEqual(cold.iconResourceName, "hko_warn_cold")
        XCTAssertNotNil(cold.swiftUIImage, "Bundled official HKO cold.png icon must load from Bundle.module")

        let tc8 = HKOWarningSignal(
            id: "TC8NE",
            nameEN: "No. 8 Northeast Gale or Storm Signal",
            nameTC: "八號東北烈風或暴風信號",
            iconResourceName: HKOWarningSignal.iconResource(forCode: "TC8NE")
        )
        XCTAssertNotNil(tc8.swiftUIImage)

        let snap = HKWeatherSnapshot(
            temperatureC: 11.36,
            humidityPercent: 56,
            maxRainfallMM: 0,
            iconCode: 51,
            activeWarnings: [cold],
            regionalReadings: [],
            updatedAt: Date()
        )
        XCTAssertEqual(snap.formattedTemperature, "11.4°C")
    }

    func testIntelligentRAPTORRealHongKongCorridors() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HKBusRAPTORTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cache = StopCacheService(cacheDirectory: tempDir)
        let kmb = await cache.loadStops(for: .kmb)?.stops ?? []
        let ctb = await cache.loadStops(for: .citybus)?.stops ?? []
        let gmb = await cache.loadStops(for: .gmb)?.stops ?? []
        let allStops = MTRStationDirectory.busStops + LightRailDirectory.busStops + kmb + ctb + gmb
        let routes = await cache.loadRoutes()?.routes ?? []
        let routesById = Dictionary(routes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let graph = await cache.loadRouteStopsGraph()

        XCTAssertGreaterThan(allStops.count, 10_000)
        XCTAssertGreaterThan(graph.count, 3_000)

        // Use 14:00 HKT daytime reference so daytime commuter routes are active and N-routes are excluded
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Hong_Kong")!
        let daytimeRef = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 14, minute: 0))!

        // 1. KT Marina (Shing Fung Rd) -> La Salle College
        let ktToLaSalle = TripPlannerService.runIntelligentRAPTOR(
            origin: CLLocationCoordinate2D(latitude: 22.3075, longitude: 114.2125),
            destination: CLLocationCoordinate2D(latitude: 22.3282, longitude: 114.1846),
            destinationName: "La Salle College",
            allStops: allStops,
            routesById: routesById,
            routeStopsGraph: graph,
            preferSheltered: false,
            referenceDate: daytimeRef
        )
        XCTAssertFalse(ktToLaSalle.isEmpty)
        print("\n=== KT Marina -> La Salle College ===")
        for r in ktToLaSalle {
            print("  \(r.totalMinutes)m | $\(r.totalEstimatedFareHKD) | walk \(Int(r.totalWalkMeters))m | \(r.summaryChain)")
            // Verify zero overnight N* routes in daytime and zero absurd >900m final walks after transfers
            for leg in r.legs {
                XCTAssertFalse(leg.routeCode.hasPrefix("N2"), "Overnight route \(leg.routeCode) must not appear at 14:00")
            }
            if r.legs.count >= 2 {
                XCTAssertLessThan(r.finalWalkMeters, 700, "Transfer leg must not drop user >700m away")
            }
        }

        // 2. Kai Tak Station -> Central
        let kaiTakToCentral = TripPlannerService.runIntelligentRAPTOR(
            origin: CLLocationCoordinate2D(latitude: 22.3304, longitude: 114.1995),
            destination: CLLocationCoordinate2D(latitude: 22.2819, longitude: 114.1583),
            destinationName: "Central",
            allStops: allStops,
            routesById: routesById,
            routeStopsGraph: graph,
            preferSheltered: false,
            referenceDate: daytimeRef
        )
        XCTAssertFalse(kaiTakToCentral.isEmpty)
        print("\n=== Kai Tak -> Central ===")
        for r in kaiTakToCentral {
            print("  \(r.totalMinutes)m | $\(r.totalEstimatedFareHKD) | walk \(Int(r.totalWalkMeters))m | \(r.summaryChain)")
        }
        if let mtrTrip = kaiTakToCentral.first(where: { $0.legs.contains(where: { $0.busOperator == .mtr }) }),
           let mtrLeg = mtrTrip.legs.first(where: { $0.busOperator == .mtr }) {
            XCTAssertNotNil(mtrLeg.mtrCarriageAdvice, "MTR legs returned by RAPTOR must include carriage advice")
        }

        // 3. Tuen Mun Ferry Pier -> Yuen Long (Light Rail / West Rail corridor)
        let tmToYL = TripPlannerService.runIntelligentRAPTOR(
            origin: CLLocationCoordinate2D(latitude: 22.3727, longitude: 113.9671),
            destination: CLLocationCoordinate2D(latitude: 22.4460, longitude: 114.0352),
            destinationName: "Yuen Long",
            allStops: allStops,
            routesById: routesById,
            routeStopsGraph: graph,
            preferSheltered: false,
            referenceDate: daytimeRef
        )
        XCTAssertFalse(tmToYL.isEmpty)
        print("\n=== Tuen Mun Ferry Pier -> Yuen Long ===")
        for r in tmToYL {
            print("  \(r.totalMinutes)m | $\(r.totalEstimatedFareHKD) | walk \(Int(r.totalWalkMeters))m | \(r.summaryChain)")
        }
    }

    // MARK: - V3 Tests

    func testNLBAndHKKFETADecoding() throws {
        let nlbJSON = """
        {
          "estimatedArrivals": [
            {
              "estimatedArrivalTime": "2026-12-28 18:00:00",
              "routeVariantName": "Via: Mui Wo Old Town",
              "departed": 0,
              "noGPS": 0,
              "wheelChair": 0
            }
          ]
        }
        """
        let nlbRes = try JSONDecoder().decode(NLBETAResponse.self, from: Data(nlbJSON.utf8))
        let nlbDTO = try XCTUnwrap(nlbRes.estimatedArrivals?.first)
        let nlbETA = try XCTUnwrap(nlbDTO.toBusETA(routeNo: "1", routeId: "1", stopId: "1", destEN: "Tai O", destTC: "大澳", sequence: 1))
        XCTAssertEqual(nlbETA.busOperator, .nlb)
        XCTAssertEqual(nlbETA.route, "1")
        XCTAssertNotNil(nlbETA.etaDate)
        XCTAssertTrue(nlbETA.remarksEN.contains("Live GPS"))

        let hkkfJSON = """
        {
          "type": "ETA",
          "version": "1.2",
          "data": [
            {
              "route_id": 2,
              "direction": "outbound",
              "date": "2026-12-28",
              "session_time": "17:40:00",
              "ETA": "2026-12-28T18:04:00+08:00"
            }
          ]
        }
        """
        let hkkfRes = try JSONDecoder().decode(HKKFETAResponse.self, from: Data(hkkfJSON.utf8))
        let hkkfDTO = try XCTUnwrap(hkkfRes.data?.first)
        let hkkfETA = try XCTUnwrap(hkkfDTO.toBusETA(routeCode: "HKKF2", pierId: "HKKF_CEN4", destEN: "Yung Shue Wan", destTC: "榕樹灣", sequence: 1))
        XCTAssertEqual(hkkfETA.busOperator, .ferry)
        XCTAssertEqual(hkkfETA.route, "HKKF2")
        XCTAssertNil(hkkfETA.etaDate, "HKKF destination-arrival ETA must never be counted down as an origin departure")
        XCTAssertTrue(hkkfETA.isEstimated)
        XCTAssertTrue(hkkfETA.remarksEN.contains("17:40"))
        XCTAssertTrue(hkkfETA.remarksEN.contains("18:04"))
    }

    func testTramAndFerryDirectoriesAndScheduledETAs() throws {
        XCTAssertGreaterThanOrEqual(TramDirectory.stops.count, 30)
        XCTAssertEqual(TramDirectory.routes.count, 3)
        XCTAssertGreaterThanOrEqual(FerryDirectory.piers.count, 10)
        XCTAssertFalse(FerryDirectory.hkkfQueries(forPierId: "HKKF_CEN4").isEmpty)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Hong_Kong")!
        let noon = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12, minute: 0)))

        let tramETAs = TramDirectory.scheduledETAs(forStopId: "PFS", referenceDate: noon)
        XCTAssertFalse(tramETAs.isEmpty)
        XCTAssertTrue(tramETAs.allSatisfy { $0.busOperator == .tram && $0.etaDate != nil })

        let starFerryETAs = FerryDirectory.scheduledETAs(forPierId: "SF_CEN", referenceDate: noon)
        XCTAssertFalse(starFerryETAs.isEmpty)
        XCTAssertTrue(starFerryETAs.allSatisfy { $0.busOperator == .ferry && $0.route == "SF1" })
    }

    func testJointOperatedRouteMerging() throws {
        let base = Date()
        let etas = [
            BusETA(id: "k1", busOperator: .kmb, route: "101", direction: "O", destinationEN: "KENNEDY TOWN", destinationTC: "堅尼地城", etaDate: base.addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1),
            BusETA(id: "c1", busOperator: .citybus, route: "101", direction: "outbound", destinationEN: "Kennedy Town", destinationTC: "堅尼地城", etaDate: base.addingTimeInterval(420), remarksEN: "", remarksTC: "", etaSequence: 1),
            BusETA(id: "k2", busOperator: .kmb, route: "101", direction: "O", destinationEN: "KENNEDY TOWN", destinationTC: "堅尼地城", etaDate: base.addingTimeInterval(840), remarksEN: "", remarksTC: "", etaSequence: 2),
            BusETA(id: "g1", busOperator: .gmb, route: "46", direction: "1", destinationEN: "Lai Yiu", destinationTC: "麗瑤", etaDate: base.addingTimeInterval(300), remarksEN: "", remarksTC: "", etaSequence: 1)
        ]

        let merged = BusETAMerger.mergeGroups(from: etas)
        XCTAssertEqual(merged.count, 2, "KMB 101 and CTB 101 must merge into ONE group")

        let joint101 = try XCTUnwrap(merged.first(where: { $0.route == "101" }))
        XCTAssertTrue(joint101.isJointOperated)
        XCTAssertEqual(joint101.operators, [.kmb, .citybus])
        XCTAssertEqual(joint101.departures.map(\.busOperator), [.kmb, .citybus, .kmb])
    }

    func testTrafficAlertXMLParsingAndExtraction() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <list>
          <message>
            <INCIDENT_NUMBER>IN-26-09999</INCIDENT_NUMBER>
            <INCIDENT_HEADING_EN>Rail Disruption</INCIDENT_HEADING_EN>
            <INCIDENT_HEADING_CN>鐵路事故</INCIDENT_HEADING_CN>
            <INCIDENT_DETAIL_EN>Service Delay</INCIDENT_DETAIL_EN>
            <INCIDENT_DETAIL_CN>服務延誤</INCIDENT_DETAIL_CN>
            <LOCATION_EN>Cross Harbour Tunnel</LOCATION_EN>
            <LOCATION_CN>紅磡海底隧道</LOCATION_CN>
            <ANNOUNCEMENT_DATE>2026-12-28T17:44:00</ANNOUNCEMENT_DATE>
            <INCIDENT_STATUS_EN>NEW</INCIDENT_STATUS_EN>
            <ID>999001</ID>
            <CONTENT_EN>Due to signal fault on Tsuen Wan Line, trains are delayed. Bus route 101 is diverted.</CONTENT_EN>
            <CONTENT_CN>因荃灣線信號故障，列車服務延誤。巴士路線101改道。</CONTENT_CN>
          </message>
        </list>
        """
        let alerts = TrafficAlertXMLParser.parse(data: Data(xml.utf8))
        XCTAssertEqual(alerts?.count, 1)
        let alert = try XCTUnwrap(alerts?.first)
        XCTAssertEqual(alert.severity, .high)
        XCTAssertTrue(alert.affectedMTRLines.contains("TWL"))
        XCTAssertTrue(alert.affectedRoutes.contains("101"))
        XCTAssertTrue(alert.affectedCorridors.contains("CHT"))

        let hits = TrafficAlertService.alertsAffecting(routeCode: "TWL", busOperator: .mtr, in: alerts ?? [])
        XCTAssertEqual(hits.count, 1)
    }

    func testMTRExitGuideAndBestCarriageRecommendation() throws {
        // 1. Direction-aware UP vs DOWN flipping: same physical platformPosition (0.2) flips from front cars to rear cars!
        let upCars = MTRExitAndCarriageDirectory.carsFor(platformPosition: 0.2, totalCars: 8, isMovingUp: true)
        let downCars = MTRExitAndCarriageDirectory.carsFor(platformPosition: 0.2, totalCars: 8, isMovingUp: false)
        XCTAssertLessThan(upCars.first!, downCars.first!, "Direction reversal must mirror recommended car index from front")

        // 2. East Rail Line must expose 9 cars + First Class car 4
        let ealAdvice = try XCTUnwrap(
            MTRExitAndCarriageDirectory.recommend(
                lineCode: "EAL",
                boardingStationCode: "SHT",
                alightingStationCode: "KOT",
                nextLeg: TripLeg(
                    id: "next-ktl",
                    busOperator: .mtr,
                    routeCode: "KTL",
                    displayRouteName: "Kwun Tong Line",
                    boardingStop: BusStop(stopId: "KOT", busOperator: .mtr, nameEN: "Kowloon Tong", nameTC: "九龍塘", latitude: 22.3369, longitude: 114.1761),
                    alightingStop: BusStop(stopId: "MOK", busOperator: .mtr, nameEN: "Mong Kok", nameTC: "旺角", latitude: 22.3193, longitude: 114.1694),
                    stopCount: 3,
                    estimatedRideMinutes: 6
                )
            )
        )
        XCTAssertEqual(ealAdvice.totalCars, 9)
        XCTAssertEqual(ealAdvice.firstClassCar, 4)
        XCTAssertTrue(ealAdvice.reasonEN.contains("Kwun Tong Line"))

        // 3. Nearest exit guide for Central -> Exchange Square / Piers (Exit A)
        let exitAdvice = try XCTUnwrap(
            MTRExitAndCarriageDirectory.recommend(
                lineCode: "TWL",
                boardingStationCode: "TST",
                alightingStationCode: "CEN",
                destinationCoordinate: CLLocationCoordinate2D(latitude: 22.2832, longitude: 114.1577)
            )
        )
        XCTAssertEqual(exitAdvice.exitInfo?.exitCode, "A")
        XCTAssertFalse(exitAdvice.shortCarLabel.isEmpty)
    }

    func testViewportStopClustering() throws {
        let stops = [
            BusStop(stopId: "1", busOperator: .kmb, nameEN: "A", nameTC: "甲", latitude: 22.3190, longitude: 114.1690),
            BusStop(stopId: "2", busOperator: .kmb, nameEN: "B", nameTC: "乙", latitude: 22.3192, longitude: 114.1692),
            BusStop(stopId: "3", busOperator: .mtr, nameEN: "C", nameTC: "丙", latitude: 22.3191, longitude: 114.1691),
            BusStop(stopId: "4", busOperator: .ferry, nameEN: "Far Pier", nameTC: "遠碼頭", latitude: 22.2870, longitude: 114.1610)
        ]
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 22.30, longitude: 114.17),
            span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
        )
        let result = MapStopCluster.cluster(stops: stops, region: region, gridDivisions: 10.0)
        XCTAssertEqual(result.clusters.count, 1)
        XCTAssertEqual(result.clusters.first?.count, 3)
        XCTAssertEqual(result.clusters.first?.dominantOperator, .mtr)
        XCTAssertEqual(result.singles.count, 1)
    }

    func testSharedWidgetStoreRoundTrip() throws {
        let suiteName = "HKBusWidgetTest-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SharedWidgetStore(defaults: defaults)
        let fav = BusStop(stopId: "MOK", busOperator: .mtr, nameEN: "Mong Kok", nameTC: "旺角", latitude: 22.3193, longitude: 114.1694)
        let snap = WidgetSnapshot(
            favoriteStops: [fav],
            pinnedETAs: [
                WidgetPinnedETA(
                    id: "p1",
                    busOperator: .kmb,
                    route: "101",
                    destinationEN: "Kennedy Town",
                    destinationTC: "堅尼地城",
                    etaDate: Date().addingTimeInterval(300),
                    secondaryETADates: [Date().addingTimeInterval(900)],
                    stopId: "MOK",
                    stopNameEN: "Mong Kok",
                    stopNameTC: "旺角"
                )
            ],
            homeName: "Kai Tak",
            workName: "La Salle",
            activeAlertCount: 2
        )
        store.saveSnapshot(snap, reloadWidgets: false)
        let loaded = store.loadSnapshot()
        XCTAssertEqual(loaded.favoriteStops.first?.stopId, "MOK")
        XCTAssertEqual(loaded.pinnedETAs.first?.route, "101")
        XCTAssertEqual(loaded.homeName, "Kai Tak")
        XCTAssertEqual(loaded.activeAlertCount, 2)

        let ctx = WidgetTrackedActivityContext(stopId: "MOK", operatorRaw: "KMB", route: "101", direction: "O", stopName: "Mong Kok", destination: "Central")
        store.saveTrackedActivityContext(ctx)
        XCTAssertEqual(store.loadTrackedActivityContext()?.route, "101")
    }

    // MARK: - V3.1 Audit Regression Tests

    func testDirectionAwareETAMatching() throws {
        let mtrLeg = TripLeg(
            id: "twl-up",
            busOperator: .mtr,
            routeCode: "TWL",
            displayRouteName: "Tsuen Wan Line",
            boardingStop: BusStop(stopId: "TST", busOperator: .mtr, nameEN: "Tsim Sha Tsui", nameTC: "尖沙咀", latitude: 22.2976, longitude: 114.1722),
            alightingStop: BusStop(stopId: "MOK", busOperator: .mtr, nameEN: "Mong Kok", nameTC: "旺角", latitude: 22.3193, longitude: 114.1694),
            stopCount: 3,
            estimatedRideMinutes: 6,
            direction: "UP"
        )
        let upTrain = BusETA(id: "u", busOperator: .mtr, route: "TWL", direction: "UP", destinationEN: "Tsuen Wan", destinationTC: "荃灣", etaDate: Date().addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1)
        let downTrain = BusETA(id: "d", busOperator: .mtr, route: "TWL", direction: "DOWN", destinationEN: "Central", destinationTC: "中環", etaDate: Date().addingTimeInterval(120), remarksEN: "", remarksTC: "", etaSequence: 1)
        XCTAssertTrue(TripPlannerService.matchesLegDirection(eta: upTrain, leg: mtrLeg))
        XCTAssertFalse(TripPlannerService.matchesLegDirection(eta: downTrain, leg: mtrLeg), "Wrong-direction MTR train must be rejected")
    }

    func testEALFirstClassCarMirroredAndAvoided() throws {
        let ktlLeg = TripLeg(
            id: "ktl", busOperator: .mtr, routeCode: "KTL", displayRouteName: "KTL",
            boardingStop: BusStop(stopId: "KOT", busOperator: .mtr, nameEN: "KOT", nameTC: "九龍塘", latitude: 22.3369, longitude: 114.1761),
            alightingStop: BusStop(stopId: "MOK", busOperator: .mtr, nameEN: "MOK", nameTC: "旺角", latitude: 22.3193, longitude: 114.1694),
            stopCount: 3, estimatedRideMinutes: 6
        )
        // Southbound (DOWN): SHT -> KOT -> First Class is Car 4
        let south = try XCTUnwrap(MTRExitAndCarriageDirectory.recommend(lineCode: "EAL", boardingStationCode: "SHT", alightingStationCode: "KOT", nextLeg: ktlLeg))
        XCTAssertEqual(south.firstClassCar, 4)
        XCTAssertFalse(south.recommendedCars.contains(4), "Standard commuter advice must avoid First Class Car 4 southbound")

        // Northbound (UP): KOT -> SHT -> First Class is Car 6
        let north = try XCTUnwrap(MTRExitAndCarriageDirectory.recommend(lineCode: "EAL", boardingStationCode: "KOT", alightingStationCode: "SHT", destinationCoordinate: CLLocationCoordinate2D(latitude: 22.3822, longitude: 114.1879)))
        XCTAssertEqual(north.firstClassCar, 6)
        XCTAssertFalse(north.recommendedCars.contains(6), "Standard commuter advice must avoid First Class Car 6 northbound")
    }

    func testAccurateAirportExpressAndUnifiedMTRFares() throws {
        XCTAssertEqual(TripPlannerService.airportExpressFareHKD(from: "HOK", to: "AIR"), 110.0)
        XCTAssertEqual(TripPlannerService.airportExpressFareHKD(from: "KOW", to: "AIR"), 100.0)
        XCTAssertEqual(TripPlannerService.airportExpressFareHKD(from: "TSY", to: "AIR"), 65.0)

        let leg1 = TripLeg(
            id: "1", busOperator: .mtr, routeCode: "TML", displayRouteName: "TML",
            boardingStop: BusStop(stopId: "KAT", busOperator: .mtr, nameEN: "Kai Tak", nameTC: "啟德", latitude: 22.3304, longitude: 114.1995),
            alightingStop: BusStop(stopId: "HUH", busOperator: .mtr, nameEN: "Hung Hom", nameTC: "紅磡", latitude: 22.3029, longitude: 114.1816),
            stopCount: 3, estimatedRideMinutes: 6, estimatedFareHKD: 7.5
        )
        let leg2 = TripLeg(
            id: "2", busOperator: .mtr, routeCode: "EAL", displayRouteName: "EAL",
            boardingStop: BusStop(stopId: "HUH", busOperator: .mtr, nameEN: "Hung Hom", nameTC: "紅磡", latitude: 22.3029, longitude: 114.1816),
            alightingStop: BusStop(stopId: "ADM", busOperator: .mtr, nameEN: "Admiralty", nameTC: "金鐘", latitude: 22.2790, longitude: 114.1646),
            stopCount: 2, estimatedRideMinutes: 7, estimatedFareHKD: 7.5
        )
        let unified = TripPlannerService.estimateTotalItineraryFareHKD(legs: [leg1, leg2])
        XCTAssertLessThan(unified, 12.0, "Consecutive MTR legs must be priced as one unified journey, not summed separately")
    }

    func testJointRouteMergerSeparatesDifferentTermini() throws {
        let base = Date()
        let etas = [
            BusETA(id: "k1", busOperator: .kmb, route: "101", direction: "O", destinationEN: "KENNEDY TOWN", destinationTC: "堅尼地城", etaDate: base.addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1),
            BusETA(id: "c1", busOperator: .citybus, route: "101", direction: "O", destinationEN: "Central", destinationTC: "中環", etaDate: base.addingTimeInterval(360), remarksEN: "", remarksTC: "", etaSequence: 1)
        ]
        let merged = BusETAMerger.mergeGroups(from: etas)
        XCTAssertEqual(merged.count, 2, "Different termini must not merge and mislabel each other")
    }

    func testBundledDataHygieneAndMalformedXMLSafety() async throws {
        let kmb = await StopCacheService.shared.loadStops(for: .kmb)
        let outOfHK = (kmb?.stops ?? []).filter { $0.latitude < 22.15 || $0.latitude > 22.58 }
        XCTAssertTrue(outOfHK.isEmpty, "Bundled KMB stops must all sit within Hong Kong bounds")

        let graph = await StopCacheService.shared.loadRouteStopsGraph()
        let dupRoutes = graph.filter { (_, seq) in (0..<max(0, seq.count - 1)).contains { seq[$0] == seq[$0 + 1] } }
        XCTAssertTrue(dupRoutes.isEmpty, "Bundled route graph must have zero consecutive duplicate stops")

        let badXML = Data("<html><body>502 Bad Gateway</body>".utf8)
        XCTAssertNil(TrafficAlertXMLParser.parse(data: badXML), "Malformed XML must return nil so existing safety alerts are preserved")
    }

    func testTrafficAlertMultiRouteAndCorridorMatching() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <list>
          <message>
            <INCIDENT_HEADING_EN>Road Incident</INCIDENT_HEADING_EN>
            <LOCATION_EN>Cross Harbour Tunnel</LOCATION_EN>
            <ID>999002</ID>
            <CONTENT_EN>Due to accident, bus routes 101, 104 and 111 are diverted.</CONTENT_EN>
          </message>
        </list>
        """
        let alerts = try XCTUnwrap(TrafficAlertXMLParser.parse(data: Data(xml.utf8)))
        let alert = try XCTUnwrap(alerts.first)
        XCTAssertTrue(alert.affectedRoutes.contains("101"))
        XCTAssertTrue(alert.affectedRoutes.contains("104"))
        XCTAssertTrue(alert.affectedRoutes.contains("111"))
        XCTAssertFalse(TrafficAlertService.alertsAffecting(routeCode: "118", busOperator: .kmb, in: alerts).isEmpty, "CHT corridor should match 1xx cross-harbour routes")
    }

    func testTramETAsDeterministicAndOvernightRailClosed() async throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Hong_Kong")!
        let noon = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12, minute: 0)))
        let a = TramDirectory.scheduledETAs(forStopId: "PFS", referenceDate: noon)
        let b = TramDirectory.scheduledETAs(forStopId: "PFS", referenceDate: noon)
        XCTAssertEqual(a.map(\.etaDate), b.map(\.etaDate))

        let threeAM = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 3, minute: 0)))
        let graph: [String: [String]] = ["MTR:TML:O": ["MTR:KAT", "MTR:TKW", "MTR:HOM", "MTR:HUH"]]
        let mtrOnly = TripPlannerService.runIntelligentRAPTOR(
            origin: CLLocationCoordinate2D(latitude: 22.3304, longitude: 114.1995),
            destination: CLLocationCoordinate2D(latitude: 22.3029, longitude: 114.1816),
            destinationName: "Hung Hom",
            allStops: MTRStationDirectory.busStops,
            routesById: [:],
            routeStopsGraph: graph,
            preferSheltered: false,
            referenceDate: threeAM
        )
        XCTAssertTrue(mtrOnly.allSatisfy { $0.legs.isEmpty }, "MTR must not operate at 03:00 HK time")
    }

    // MARK: - Muse Audit Regression Tests (2026-12-29)

    func testLRTDirectionAwareETAMatching() throws {
        let stopA = BusStop(stopId: "280", busOperator: .lrt, nameEN: "Town Centre", nameTC: "市中心", latitude: 22.39136, longitude: 113.97489)
        let stopB = BusStop(stopId: "100", busOperator: .lrt, nameEN: "Siu Hong", nameTC: "兆康", latitude: 22.4119, longitude: 113.97822)

        let lrt505Dir1 = TripLeg(
            id: "lrt-505-1", busOperator: .lrt, routeCode: "505", displayRouteName: "505",
            boardingStop: stopA, alightingStop: stopB, stopCount: 4, estimatedRideMinutes: 10, direction: "1"
        )
        let toSiuHong = BusETA(id: "e1", busOperator: .lrt, route: "505", direction: "P1", destinationEN: "Siu Hong", destinationTC: "兆康", etaDate: Date().addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1)
        let toSamShing = BusETA(id: "e2", busOperator: .lrt, route: "505", direction: "P2", destinationEN: "Sam Shing", destinationTC: "三聖", etaDate: Date().addingTimeInterval(120), remarksEN: "", remarksTC: "", etaSequence: 1)
        XCTAssertTrue(TripPlannerService.matchesLegDirection(eta: toSiuHong, leg: lrt505Dir1))
        XCTAssertFalse(TripPlannerService.matchesLegDirection(eta: toSamShing, leg: lrt505Dir1), "Wrong-direction LRT 505 train must be rejected")

        let lrt751Dir1 = TripLeg(
            id: "lrt-751-1", busOperator: .lrt, routeCode: "751", displayRouteName: "751",
            boardingStop: stopA, alightingStop: stopB, stopCount: 4, estimatedRideMinutes: 10, direction: "1"
        )
        let toTinYat = BusETA(id: "e3", busOperator: .lrt, route: "751", direction: "P1", destinationEN: "Tin Yat", destinationTC: "天逸", etaDate: Date().addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1)
        let toYauOi = BusETA(id: "e4", busOperator: .lrt, route: "751", direction: "P2", destinationEN: "Yau Oi", destinationTC: "友愛", etaDate: Date().addingTimeInterval(120), remarksEN: "", remarksTC: "", etaSequence: 1)
        XCTAssertTrue(TripPlannerService.matchesLegDirection(eta: toTinYat, leg: lrt751Dir1))
        XCTAssertFalse(TripPlannerService.matchesLegDirection(eta: toYauOi, leg: lrt751Dir1), "Wrong-direction LRT 751 train must be rejected")

        let lrt705Circular = TripLeg(
            id: "lrt-705-1", busOperator: .lrt, routeCode: "705", displayRouteName: "705",
            boardingStop: stopA, alightingStop: stopB, stopCount: 4, estimatedRideMinutes: 10, direction: "1"
        )
        let loopTrain = BusETA(id: "e5", busOperator: .lrt, route: "705", direction: "P1", destinationEN: "Tin Wing", destinationTC: "天榮", etaDate: Date().addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1)
        XCTAssertTrue(TripPlannerService.matchesLegDirection(eta: loopTrain, leg: lrt705Circular))

        let unknownDir = TripLeg(
            id: "lrt-unk", busOperator: .lrt, routeCode: "505", displayRouteName: "505",
            boardingStop: stopA, alightingStop: stopB, stopCount: 4, estimatedRideMinutes: 10, direction: ""
        )
        XCTAssertFalse(TripPlannerService.matchesLegDirection(eta: toSiuHong, leg: unknownDir), "Unknown LRT direction must never blindly match")

        let mtrNoDir = BusETA(id: "m0", busOperator: .mtr, route: "TWL", direction: "", destinationEN: "Tsuen Wan", destinationTC: "荃灣", etaDate: Date().addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1)
        let mtrLeg = TripLeg(id: "ml", busOperator: .mtr, routeCode: "TWL", displayRouteName: "TWL", boardingStop: BusStop(stopId: "TST", busOperator: .mtr, nameEN: "TST", nameTC: "尖沙咀", latitude: 22.2976, longitude: 114.1722), alightingStop: BusStop(stopId: "MOK", busOperator: .mtr, nameEN: "MOK", nameTC: "旺角", latitude: 22.3193, longitude: 114.1694), stopCount: 3, estimatedRideMinutes: 6, direction: "UP")
        XCTAssertFalse(TripPlannerService.matchesLegDirection(eta: mtrNoDir, leg: mtrLeg), "MTR ETA with empty direction must not match")
    }

    @MainActor
    func testRouteMetadataNoWrongDirectionFallback() async throws {
        let vm = BusMapViewModel()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HKBusMetaTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        // Load bundled routes via fresh BusMapViewModel backed by isolated cache
        let cache = StopCacheService(cacheDirectory: tempDir)
        let vmIsolated = BusMapViewModel(cacheService: cache)
        await vmIsolated.loadStops()

        let wrongDir = BusETA(
            id: "wrong", busOperator: .kmb, route: "1A", direction: "X",
            destinationEN: "NONEXISTENT TERMINUS XYZ", destinationTC: "不存在總站",
            etaDate: Date().addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1
        )
        XCTAssertNil(vmIsolated.routeMetadata(for: wrongDir), "Multi-direction route must not fall back to list.first on mismatch")

        let tcOnlyMatch = BusETA(
            id: "tc", busOperator: .kmb, route: "1A", direction: "",
            destinationEN: "", destinationTC: "尖沙咀碼頭",
            etaDate: Date().addingTimeInterval(180), remarksEN: "", remarksTC: "", etaSequence: 1
        )
        let resolved = try XCTUnwrap(vmIsolated.routeMetadata(for: tcOnlyMatch))
        XCTAssertTrue(resolved.destTC.contains("尖沙咀碼頭"))
        _ = vm
    }

    func testTramAndFerryEstimatedFlagsAndHeadwayLabels() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Hong_Kong")!
        let noon = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 12, minute: 0)))

        let tram = try XCTUnwrap(TramDirectory.scheduledETAs(forStopId: "PFS", referenceDate: noon).first)
        XCTAssertTrue(tram.isEstimated)
        XCTAssertTrue(tram.remarksEN.contains("Estimated"))
        XCTAssertTrue(tram.remarksTC.contains("預計"))
        XCTAssertTrue(tram.formattedCountdown(from: noon).contains("~") || tram.formattedCountdown(from: noon).contains("約"))

        let star = try XCTUnwrap(FerryDirectory.scheduledETAs(forPierId: "SF_CEN", referenceDate: noon).first)
        XCTAssertTrue(star.isEstimated)
        XCTAssertTrue(star.remarksEN.contains("Estimated headway"))
        XCTAssertTrue(star.remarksTC.contains("預計班距"))
        XCTAssertTrue(star.formattedCountdown(from: noon).contains("~") || star.formattedCountdown(from: noon).contains("約"))
    }

    func testVersionedGraphAndStopIndexCacheRoundTrip() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HKBusGraphCacheTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let freshCache = StopCacheService(cacheDirectory: tempDir, ttl: 86_400)
        await freshCache.saveRouteStopsGraph(["KMB:1A:O:1": ["KMB:A", "KMB:B"]])
        await freshCache.saveStopRoutesIndex(["KMB:A": ["KMB:1A:O:1"]])
        await freshCache.saveGMBRouteMeta(["100:1": GMBRouteMeta(routeId: 100, routeCode: "1", destEN: "Central", destTC: "中環", routeSeq: 1)])

        let loadedGraph = await freshCache.loadRouteStopsGraphWithMeta()
        XCTAssertEqual(loadedGraph.graph["KMB:1A:O:1"], ["KMB:A", "KMB:B"])
        XCTAssertTrue(loadedGraph.isFresh)

        let loadedIndex = await freshCache.loadStopRoutesIndexWithMeta()
        XCTAssertEqual(loadedIndex.index["KMB:A"], ["KMB:1A:O:1"])
        XCTAssertTrue(loadedIndex.isFresh)

        let loadedMeta = await freshCache.loadGMBRouteMetaWithMeta()
        XCTAssertEqual(loadedMeta?.meta["100:1"]?.routeCode, "1")
        XCTAssertEqual(loadedMeta?.isFresh, true)

        let expiredCache = StopCacheService(cacheDirectory: tempDir, ttl: -1)
        let expiredGraph = await expiredCache.loadRouteStopsGraphWithMeta()
        let expiredIndex = await expiredCache.loadStopRoutesIndexWithMeta()
        let expiredMeta = await expiredCache.loadGMBRouteMetaWithMeta()
        XCTAssertFalse(expiredGraph.isFresh)
        XCTAssertFalse(expiredIndex.isFresh)
        XCTAssertEqual(expiredMeta?.isFresh, false)
    }

    func testNLBPublicHolidayCalendar() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Hong_Kong")!
        let jan1 = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 10)))
        let oct1 = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 10, day: 1, hour: 10)))
        let xmas = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 10)))
        let sunday = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 10)))
        let normalWed = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 10)))

        XCTAssertTrue(HKPublicHolidayCalendar.isPublicHolidayOrSunday(jan1))
        XCTAssertTrue(HKPublicHolidayCalendar.isPublicHolidayOrSunday(oct1))
        XCTAssertTrue(HKPublicHolidayCalendar.isPublicHolidayOrSunday(xmas))
        XCTAssertTrue(HKPublicHolidayCalendar.isPublicHolidayOrSunday(sunday))
        XCTAssertFalse(HKPublicHolidayCalendar.isPublicHolidayOrSunday(normalWed))
    }

    func testAppGroupMigrationHelper() throws {
        let suiteName = "HKBusMigrateTest-\(UUID().uuidString)"
        let target = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let testKey = "hkbus.test.migration.\(UUID().uuidString)"
        defer {
            target.removePersistentDomain(forName: suiteName)
            UserDefaults.standard.removeObject(forKey: testKey)
        }

        UserDefaults.standard.set(["MTR:CEN"], forKey: testKey)
        SharedWidgetStore.migrateFromStandardIfNeeded(keys: [testKey], to: target)
        XCTAssertEqual(target.stringArray(forKey: testKey), ["MTR:CEN"])
    }

    func testTripFareEstimatedLabelFormatting() throws {
        let stop = BusStop(stopId: "CEN", busOperator: .mtr, nameEN: "Central", nameTC: "中環", latitude: 22.2819, longitude: 114.1583)
        let leg = TripLeg(
            id: "l1", busOperator: .mtr, routeCode: "TWL", displayRouteName: "TWL",
            boardingStop: stop, alightingStop: stop, stopCount: 2, estimatedRideMinutes: 5, estimatedFareHKD: 12.5
        )
        let itin = TripItinerary(
            id: "i1", originCoordinate: stop.coordinate, destinationCoordinate: stop.coordinate, destinationName: "Test",
            legs: [leg], initialWalkMeters: 0, initialWalkMinutes: 0, transferWalkMeters: [], finalWalkMeters: 0, finalWalkMinutes: 0,
            totalMinutes: 5, totalEstimatedFareHKD: 12.5, verificationBadges: [], isLiveVerified: false
        )
        XCTAssertEqual(leg.formattedFare, "~$12.5")
        let total = try XCTUnwrap(itin.formattedTotalFare)
        XCTAssertTrue(total.contains("~") || total.contains("約"))
    }
}
