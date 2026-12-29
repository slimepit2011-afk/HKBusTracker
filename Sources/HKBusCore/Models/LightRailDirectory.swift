import Foundation

/// Official directory of all 68 Hong Kong MTR Light Rail (輕鐵) stations,
/// coordinates, stop codes, and serving routes.
/// Live schedules queried via `https://rt.data.gov.hk/v1/transport/mtr/lrt/getSchedule?station_id={id}`.
public enum LightRailDirectory {
    public struct StationMeta: Sendable {
        public let stationId: String
        public let code: String
        public let nameEN: String
        public let nameTC: String
        public let latitude: Double
        public let longitude: Double
        public let routes: [String]
    }

    public static let stations: [StationMeta] = [
        StationMeta(stationId: "1", code: "FEP", nameEN: "Tuen Mun Ferry Pier", nameTC: "屯門碼頭", latitude: 22.37271, longitude: 113.96712, routes: ["507", "614P", "615P", "610", "614", "615"]),
        StationMeta(stationId: "10", code: "MEG", nameEN: "Melody Garden", nameTC: "美樂", latitude: 22.37505, longitude: 113.96111, routes: ["615P", "610", "615"]),
        StationMeta(stationId: "15", code: "BUT", nameEN: "Butterfly", nameTC: "蝴蝶", latitude: 22.37817, longitude: 113.96166, routes: ["615P", "610", "615"]),
        StationMeta(stationId: "20", code: "LRD", nameEN: "Light Rail Depot", nameTC: "輕鐵車廠", latitude: 22.38181, longitude: 113.96342, routes: ["615P", "610", "615"]),
        StationMeta(stationId: "30", code: "LUM", nameEN: "Lung Mun", nameTC: "龍門", latitude: 22.38526, longitude: 113.96498, routes: ["615P", "610", "615"]),
        StationMeta(stationId: "40", code: "TSS", nameEN: "Tsing Shan Tsuen", nameTC: "青山村", latitude: 22.3904, longitude: 113.96696, routes: ["615P", "610", "615"]),
        StationMeta(stationId: "50", code: "TWN", nameEN: "Tsing Wun", nameTC: "青雲", latitude: 22.39434, longitude: 113.9674, routes: ["615P", "610", "615"]),
        StationMeta(stationId: "60", code: "KIO", nameEN: "Kin On", nameTC: "建安", latitude: 22.39513, longitude: 113.9689, routes: ["505"]),
        StationMeta(stationId: "70", code: "HOT", nameEN: "Ho Tin", nameTC: "河田", latitude: 22.39738, longitude: 113.97313, routes: ["507", "751"]),
        StationMeta(stationId: "75", code: "CYB", nameEN: "Choy Yee Bridge", nameTC: "蔡意橋", latitude: 22.39993, longitude: 113.97417, routes: ["507", "751"]),
        StationMeta(stationId: "80", code: "AFF", nameEN: "Affluence", nameTC: "澤豐", latitude: 22.40349, longitude: 113.97589, routes: ["610", "751"]),
        StationMeta(stationId: "90", code: "TMH", nameEN: "Tuen Mun Hospital", nameTC: "屯門醫院", latitude: 22.40777, longitude: 113.97715, routes: ["610", "751"]),
        StationMeta(stationId: "100", code: "SHL", nameEN: "Siu Hong", nameTC: "兆康", latitude: 22.4119, longitude: 113.97822, routes: ["505", "614P", "615P", "610", "614", "615", "751"]),
        StationMeta(stationId: "110", code: "KEL", nameEN: "Kei Lun", nameTC: "麒麟", latitude: 22.41097, longitude: 113.97634, routes: ["505", "615P"]),
        StationMeta(stationId: "120", code: "CHC", nameEN: "Ching Chung", nameTC: "青松", latitude: 22.40729, longitude: 113.97252, routes: ["505", "615P", "615"]),
        StationMeta(stationId: "130", code: "KIS", nameEN: "Kin Sang", nameTC: "建生", latitude: 22.40673, longitude: 113.96918, routes: ["505", "615P", "615"]),
        StationMeta(stationId: "140", code: "TNK", nameEN: "Tin King", nameTC: "田景", latitude: 22.40771, longitude: 113.96643, routes: ["505", "507", "615P", "615"]),
        StationMeta(stationId: "150", code: "LEK", nameEN: "Leung King", nameTC: "良景", latitude: 22.40669, longitude: 113.96363, routes: ["505", "507", "615P", "615"]),
        StationMeta(stationId: "160", code: "SAW", nameEN: "San Wai", nameTC: "新圍", latitude: 22.40529, longitude: 113.96442, routes: ["505", "507", "615P", "615"]),
        StationMeta(stationId: "170", code: "SHP", nameEN: "Shek Pai", nameTC: "石排", latitude: 22.40138, longitude: 113.96769, routes: ["505", "615P", "610", "615"]),
        StationMeta(stationId: "180", code: "SKN", nameEN: "Shan King (North)", nameTC: "山景(北)", latitude: 22.39851, longitude: 113.96662, routes: ["505"]),
        StationMeta(stationId: "190", code: "SKS", nameEN: "Shan King (South)", nameTC: "山景(南)", latitude: 22.39662, longitude: 113.96598, routes: ["505"]),
        StationMeta(stationId: "200", code: "MIK", nameEN: "Ming Kum", nameTC: "鳴琴", latitude: 22.39706, longitude: 113.96734, routes: ["505", "615P", "610", "615"]),
        StationMeta(stationId: "212", code: "THN", nameEN: "Tai Hing (North)", nameTC: "大興(北)", latitude: 22.4046, longitude: 113.96998, routes: ["507", "610"]),
        StationMeta(stationId: "220", code: "THS", nameEN: "Tai Hing (South)", nameTC: "大興(南)", latitude: 22.40267, longitude: 113.97197, routes: ["507", "610"]),
        StationMeta(stationId: "230", code: "NGW", nameEN: "Ngan Wai", nameTC: "銀圍", latitude: 22.40239, longitude: 113.97484, routes: ["507", "610"]),
        StationMeta(stationId: "240", code: "SHE", nameEN: "Siu Hei", nameTC: "兆禧", latitude: 22.37524, longitude: 113.9669, routes: ["507", "614P", "614"]),
        StationMeta(stationId: "250", code: "TSP", nameEN: "Hoi Wong Road", nameTC: "海皇路", latitude: 22.38116, longitude: 113.97041, routes: ["507", "614P", "614"]),
        StationMeta(stationId: "260", code: "GOG", nameEN: "Goodview Garden", nameTC: "豐景園", latitude: 22.38327, longitude: 113.97299, routes: ["507", "614P", "614"]),
        StationMeta(stationId: "265", code: "SIL", nameEN: "Siu Lun", nameTC: "兆麟", latitude: 22.38456, longitude: 113.97509, routes: ["505", "507", "614P", "614"]),
        StationMeta(stationId: "270", code: "ONT", nameEN: "On Ting", nameTC: "安定", latitude: 22.38764, longitude: 113.97507, routes: ["505", "507", "614P", "614", "751"]),
        StationMeta(stationId: "275", code: "YAO", nameEN: "Yau Oi", nameTC: "友愛", latitude: 22.38672, longitude: 113.97352, routes: ["751"]),
        StationMeta(stationId: "280", code: "TOC", nameEN: "Town Centre", nameTC: "市中心", latitude: 22.39136, longitude: 113.97489, routes: ["505", "507", "614P", "614", "751"]),
        StationMeta(stationId: "295", code: "TML", nameEN: "Tuen Mun", nameTC: "屯門", latitude: 22.39372, longitude: 113.97331, routes: ["505", "507", "751"]),
        StationMeta(stationId: "300", code: "PUT", nameEN: "Pui To", nameTC: "杯渡", latitude: 22.39461, longitude: 113.9768, routes: ["614P", "614"]),
        StationMeta(stationId: "310", code: "HFT", nameEN: "Hoh Fuk Tong", nameTC: "何福堂", latitude: 22.39737, longitude: 113.9774, routes: ["614P", "614"]),
        StationMeta(stationId: "320", code: "SAH", nameEN: "San Hui", nameTC: "新墟", latitude: 22.40022, longitude: 113.97804, routes: ["614P", "614"]),
        StationMeta(stationId: "330", code: "PRV", nameEN: "Prime View", nameTC: "景峰", latitude: 22.40313, longitude: 113.9795, routes: ["614P", "614"]),
        StationMeta(stationId: "340", code: "FUT", nameEN: "Fung Tei", nameTC: "鳳地", latitude: 22.40674, longitude: 113.97874, routes: ["614P", "614"]),
        StationMeta(stationId: "350", code: "LTE", nameEN: "Lam Tei", nameTC: "藍地", latitude: 22.4185, longitude: 113.98163, routes: ["610", "614", "615", "751"]),
        StationMeta(stationId: "360", code: "NAW", nameEN: "Nai Wai", nameTC: "泥圍", latitude: 22.42365, longitude: 113.98632, routes: ["610", "614", "615", "751"]),
        StationMeta(stationId: "370", code: "CUT", nameEN: "Chung Uk Tsuen", nameTC: "鍾屋村", latitude: 22.42966, longitude: 113.99223, routes: ["610", "614", "615", "751"]),
        StationMeta(stationId: "380", code: "HSK", nameEN: "Hung Shui Kiu", nameTC: "洪水橋", latitude: 22.43364, longitude: 113.99736, routes: ["610", "614", "615", "751"]),
        StationMeta(stationId: "390", code: "TOF", nameEN: "Tong Fong Tsuen", nameTC: "塘坊村", latitude: 22.44011, longitude: 114.00704, routes: ["610", "614", "615", "761P"]),
        StationMeta(stationId: "400", code: "PIS", nameEN: "Ping Shan", nameTC: "屏山", latitude: 22.44282, longitude: 114.01176, routes: ["610", "614", "615", "761P"]),
        StationMeta(stationId: "425", code: "HMT", nameEN: "Hang Mei Tsuen", nameTC: "坑尾村", latitude: 22.44509, longitude: 114.00553, routes: ["751", "761P"]),
        StationMeta(stationId: "430", code: "TSL", nameEN: "Tin Shui Wai", nameTC: "天水圍", latitude: 22.44945, longitude: 114.00596, routes: ["705", "706", "751"]),
        StationMeta(stationId: "435", code: "TIT", nameEN: "Tin Tsz", nameTC: "天慈", latitude: 22.4527, longitude: 114.00602, routes: ["705", "706", "751"]),
        StationMeta(stationId: "445", code: "TIY", nameEN: "Tin Yiu", nameTC: "天耀", latitude: 22.45038, longitude: 114.00267, routes: ["705", "706", "761P"]),
        StationMeta(stationId: "448", code: "LOC", nameEN: "Locwood", nameTC: "樂湖", latitude: 22.45304, longitude: 114.00108, routes: ["705", "706", "761P"]),
        StationMeta(stationId: "450", code: "TWU", nameEN: "Tin Wu", nameTC: "天湖", latitude: 22.45499, longitude: 114.00577, routes: ["705", "706", "751"]),
        StationMeta(stationId: "455", code: "GIN", nameEN: "Ginza", nameTC: "銀座", latitude: 22.45756, longitude: 114.00489, routes: ["705", "706", "751"]),
        StationMeta(stationId: "460", code: "TSU", nameEN: "Tin Shui", nameTC: "天瑞", latitude: 22.45592, longitude: 113.99943, routes: ["705", "706", "761P"]),
        StationMeta(stationId: "468", code: "CHF", nameEN: "Chung Fu", nameTC: "頌富", latitude: 22.46203, longitude: 113.99696, routes: ["705", "706", "751", "761P"]),
        StationMeta(stationId: "480", code: "TFU", nameEN: "Tin Fu", nameTC: "天富", latitude: 22.46454, longitude: 113.9977, routes: ["705", "706", "751", "761P"]),
        StationMeta(stationId: "490", code: "CHE", nameEN: "Chestwood", nameTC: "翠湖", latitude: 22.45972, longitude: 113.99953, routes: ["751"]),
        StationMeta(stationId: "500", code: "TWI", nameEN: "Tin Wing", nameTC: "天榮", latitude: 22.45953, longitude: 114.0026, routes: ["705", "706", "751"]),
        StationMeta(stationId: "510", code: "TYU", nameEN: "Tin Yuet", nameTC: "天悅", latitude: 22.46282, longitude: 114.00156, routes: ["705", "706"]),
        StationMeta(stationId: "520", code: "TSA", nameEN: "Tin Sau", nameTC: "天秀", latitude: 22.46555, longitude: 114.00297, routes: ["705", "706"]),
        StationMeta(stationId: "530", code: "WEP", nameEN: "Wetland Park", nameTC: "濕地公園", latitude: 22.4696, longitude: 114.00246, routes: ["705", "706"]),
        StationMeta(stationId: "540", code: "THE", nameEN: "Tin Heng", nameTC: "天恒", latitude: 22.46966, longitude: 114.00076, routes: ["705", "706"]),
        StationMeta(stationId: "550", code: "TYA", nameEN: "Tin Yat", nameTC: "天逸", latitude: 22.46697, longitude: 113.99883, routes: ["705", "706", "751", "761P"]),
        StationMeta(stationId: "560", code: "SPW", nameEN: "Shui Pin Wai", nameTC: "水邊圍", latitude: 22.44446, longitude: 114.02045, routes: ["610", "614", "615", "761P"]),
        StationMeta(stationId: "570", code: "FNR", nameEN: "Fung Nin Road", nameTC: "豐年路", latitude: 22.44447, longitude: 114.0239, routes: ["610", "614", "615", "761P"]),
        StationMeta(stationId: "580", code: "HLR", nameEN: "Hong Lok Road", nameTC: "康樂路", latitude: 22.44455, longitude: 114.02661, routes: ["610", "614", "615", "761P"]),
        StationMeta(stationId: "590", code: "TTR", nameEN: "Tai Tong Road", nameTC: "大棠路", latitude: 22.44452, longitude: 114.02897, routes: ["610", "614", "615", "761P"]),
        StationMeta(stationId: "600", code: "YLL", nameEN: "Yuen Long", nameTC: "元朗", latitude: 22.44572, longitude: 114.03437, routes: ["610", "614", "615", "761P"]),
        StationMeta(stationId: "920", code: "SAS", nameEN: "Sam Shing", nameTC: "三聖", latitude: 22.3829, longitude: 113.97686, routes: ["505"])
    ]

    public static let byId: [String: StationMeta] = Dictionary(
        uniqueKeysWithValues: stations.map { ($0.stationId, $0) }
    )

    /// Returns `true` for circular Light Rail routes (705 & 706 Tin Shui Wai loops).
    public static func isCircular(route: String) -> Bool {
        route == "705" || route == "706"
    }

    /// Official termini for all 22 LRT route + direction variants (`"route:dir"` -> EN/TC destination).
    public static let terminiByRouteAndDirection: [String: (en: String, tc: String)] = [
        "505:1": ("Siu Hong", "兆康"),
        "505:2": ("Sam Shing", "三聖"),
        "507:1": ("Tin King", "田景"),
        "507:2": ("Tuen Mun Ferry Pier", "屯門碼頭"),
        "610:1": ("Yuen Long", "元朗"),
        "610:2": ("Tuen Mun Ferry Pier", "屯門碼頭"),
        "614:1": ("Yuen Long", "元朗"),
        "614:2": ("Tuen Mun Ferry Pier", "屯門碼頭"),
        "614P:1": ("Siu Hong", "兆康"),
        "614P:2": ("Tuen Mun Ferry Pier", "屯門碼頭"),
        "615:1": ("Yuen Long", "元朗"),
        "615:2": ("Tuen Mun Ferry Pier", "屯門碼頭"),
        "615P:1": ("Siu Hong", "兆康"),
        "615P:2": ("Tuen Mun Ferry Pier", "屯門碼頭"),
        "705:1": ("Tin Wing", "天榮"),
        "705:2": ("Tin Shui Wai", "天水圍"),
        "706:1": ("Tin Wing", "天榮"),
        "706:2": ("Tin Shui Wai", "天水圍"),
        "751:1": ("Tin Yat", "天逸"),
        "751:2": ("Yau Oi", "友愛"),
        "761P:1": ("Yuen Long", "元朗"),
        "761P:2": ("Tin Yat", "天逸")
    ]

    public static func terminus(route: String, direction: String) -> (en: String, tc: String)? {
        terminiByRouteAndDirection["\(route):\(direction)"]
    }

    public static var busStops: [BusStop] {
        stations.map {
            BusStop(
                stopId: $0.stationId,
                busOperator: .lrt,
                nameEN: $0.nameEN,
                nameTC: $0.nameTC,
                latitude: $0.latitude,
                longitude: $0.longitude
            )
        }
    }
}
