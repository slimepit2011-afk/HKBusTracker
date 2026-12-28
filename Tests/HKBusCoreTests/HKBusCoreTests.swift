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
}
