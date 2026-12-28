import Foundation
import SwiftUI

/// Static directory of Hong Kong MTR stations, lines, and bilingual names
/// used to plot MTR stations on the map and query `rt.data.gov.hk/v1/transport/mtr/getSchedule.php`.
public enum MTRStationDirectory {
    public struct StationMeta: Sendable {
        public let code: String
        public let nameEN: String
        public let nameTC: String
        public let latitude: Double
        public let longitude: Double
        public let lines: [String]
    }

    /// Official MTR line colors by line code.
    public static func lineColor(_ lineCode: String) -> Color {
        switch lineCode {
        case "TWL": return Color(red: 0.90, green: 0.14, blue: 0.12) // Red
        case "ISL": return Color(red: 0.00, green: 0.45, blue: 0.78) // Blue
        case "KTL": return Color(red: 0.00, green: 0.62, blue: 0.29) // Green
        case "TML": return Color(red: 0.58, green: 0.32, blue: 0.10) // Brown
        case "EAL": return Color(red: 0.35, green: 0.70, blue: 0.90) // Light Blue
        case "TCL": return Color(red: 0.95, green: 0.52, blue: 0.13) // Orange
        case "TKL": return Color(red: 0.48, green: 0.25, blue: 0.59) // Purple
        case "SIL": return Color(red: 0.67, green: 0.78, blue: 0.12) // Lime
        case "AEL": return Color(red: 0.00, green: 0.53, blue: 0.54) // Teal
        case "DRL": return Color(red: 0.92, green: 0.43, blue: 0.65) // Pink
        default:    return BusOperator.mtr.pinColor
        }
    }

    /// Bilingual MTR line names by line code.
    public static let lineNames: [String: (en: String, tc: String)] = [
        "TWL": ("Tsuen Wan Line", "荃灣線"),
        "ISL": ("Island Line", "港島線"),
        "KTL": ("Kwun Tong Line", "觀塘線"),
        "TML": ("Tuen Ma Line", "屯馬線"),
        "EAL": ("East Rail Line", "東鐵線"),
        "TCL": ("Tung Chung Line", "東涌線"),
        "TKL": ("Tseung Kwan O Line", "將軍澳線"),
        "SIL": ("South Island Line", "南港島線"),
        "AEL": ("Airport Express", "機場快線"),
        "DRL": ("Disneyland Resort Line", "迪士尼線")
    ]

    public static func localizedLineName(_ lineCode: String) -> String {
        guard let pair = lineNames[lineCode] else { return lineCode }
        return LocalizationHelper.isTraditionalChinese ? pair.tc : pair.en
    }

    /// All supported MTR stations with coordinates and serving line codes.
    public static let stations: [StationMeta] = [
        // Hong Kong Island & Cross-Harbour Core
        StationMeta(code: "KET", nameEN: "Kennedy Town", nameTC: "堅尼地城", latitude: 22.2813, longitude: 114.1288, lines: ["ISL"]),
        StationMeta(code: "HKU", nameEN: "HKU", nameTC: "香港大學", latitude: 22.2840, longitude: 114.1355, lines: ["ISL"]),
        StationMeta(code: "SYP", nameEN: "Sai Ying Pun", nameTC: "西營盤", latitude: 22.2858, longitude: 114.1426, lines: ["ISL"]),
        StationMeta(code: "SHW", nameEN: "Sheung Wan", nameTC: "上環", latitude: 22.2869, longitude: 114.1518, lines: ["ISL"]),
        StationMeta(code: "CEN", nameEN: "Central", nameTC: "中環", latitude: 22.2819, longitude: 114.1583, lines: ["TWL", "ISL"]),
        StationMeta(code: "HOK", nameEN: "Hong Kong", nameTC: "香港", latitude: 22.2850, longitude: 114.1581, lines: ["AEL", "TCL"]),
        StationMeta(code: "ADM", nameEN: "Admiralty", nameTC: "金鐘", latitude: 22.2790, longitude: 114.1646, lines: ["TWL", "ISL", "SIL", "EAL"]),
        StationMeta(code: "WAC", nameEN: "Wan Chai", nameTC: "灣仔", latitude: 22.2776, longitude: 114.1731, lines: ["ISL"]),
        StationMeta(code: "EXC", nameEN: "Exhibition Centre", nameTC: "會展", latitude: 22.2817, longitude: 114.1753, lines: ["EAL"]),
        StationMeta(code: "CAB", nameEN: "Causeway Bay", nameTC: "銅鑼灣", latitude: 22.2804, longitude: 114.1851, lines: ["ISL"]),
        StationMeta(code: "TIH", nameEN: "Tin Hau", nameTC: "天后", latitude: 22.2827, longitude: 114.1917, lines: ["ISL"]),
        StationMeta(code: "FOH", nameEN: "Fortress Hill", nameTC: "炮台山", latitude: 22.2880, longitude: 114.1941, lines: ["ISL"]),
        StationMeta(code: "NOP", nameEN: "North Point", nameTC: "北角", latitude: 22.2912, longitude: 114.2008, lines: ["ISL", "TKL"]),
        StationMeta(code: "QUB", nameEN: "Quarry Bay", nameTC: "鰂魚涌", latitude: 22.2879, longitude: 114.2096, lines: ["ISL", "TKL"]),
        StationMeta(code: "TAK", nameEN: "Tai Koo", nameTC: "太古", latitude: 22.2849, longitude: 114.2165, lines: ["ISL"]),
        StationMeta(code: "SWH", nameEN: "Sai Wan Ho", nameTC: "西灣河", latitude: 22.2821, longitude: 114.2219, lines: ["ISL"]),
        StationMeta(code: "SKW", nameEN: "Shau Kei Wan", nameTC: "筲箕灣", latitude: 22.2791, longitude: 114.2286, lines: ["ISL"]),
        StationMeta(code: "HFC", nameEN: "Heng Fa Chuen", nameTC: "杏花邨", latitude: 22.2768, longitude: 114.2398, lines: ["ISL"]),
        StationMeta(code: "CHW", nameEN: "Chai Wan", nameTC: "柴灣", latitude: 22.2643, longitude: 114.2371, lines: ["ISL"]),

        // South Island Line
        StationMeta(code: "OCP", nameEN: "Ocean Park", nameTC: "海洋公園", latitude: 22.2486, longitude: 114.1743, lines: ["SIL"]),
        StationMeta(code: "WCH", nameEN: "Wong Chuk Hang", nameTC: "黃竹坑", latitude: 22.2481, longitude: 114.1683, lines: ["SIL"]),
        StationMeta(code: "LET", nameEN: "Lei Tung", nameTC: "利東", latitude: 22.2423, longitude: 114.1560, lines: ["SIL"]),
        StationMeta(code: "SOH", nameEN: "South Horizons", nameTC: "海怡半島", latitude: 22.2426, longitude: 114.1492, lines: ["SIL"]),

        // Kowloon Core (TWL / KTL / TCL / EAL / TML)
        StationMeta(code: "TST", nameEN: "Tsim Sha Tsui", nameTC: "尖沙咀", latitude: 22.2976, longitude: 114.1722, lines: ["TWL"]),
        StationMeta(code: "ETS", nameEN: "East Tsim Sha Tsui", nameTC: "尖東", latitude: 22.2955, longitude: 114.1753, lines: ["TML"]),
        StationMeta(code: "JOR", nameEN: "Jordan", nameTC: "佐敦", latitude: 22.3049, longitude: 114.1717, lines: ["TWL"]),
        StationMeta(code: "YMT", nameEN: "Yau Ma Tei", nameTC: "油麻地", latitude: 22.3132, longitude: 114.1707, lines: ["TWL", "KTL"]),
        StationMeta(code: "MOK", nameEN: "Mong Kok", nameTC: "旺角", latitude: 22.3193, longitude: 114.1694, lines: ["TWL", "KTL"]),
        StationMeta(code: "MKK", nameEN: "Mong Kok East", nameTC: "旺角東", latitude: 22.3222, longitude: 114.1729, lines: ["EAL"]),
        StationMeta(code: "PRE", nameEN: "Prince Edward", nameTC: "太子", latitude: 22.3245, longitude: 114.1683, lines: ["TWL", "KTL"]),
        StationMeta(code: "KOW", nameEN: "Kowloon", nameTC: "九龍", latitude: 22.3048, longitude: 114.1615, lines: ["AEL", "TCL"]),
        StationMeta(code: "AUS", nameEN: "Austin", nameTC: "柯士甸", latitude: 22.3049, longitude: 114.1665, lines: ["TML"]),
        StationMeta(code: "OLY", nameEN: "Olympic", nameTC: "奧運", latitude: 22.3178, longitude: 114.1602, lines: ["TCL"]),
        StationMeta(code: "NAC", nameEN: "Nam Cheong", nameTC: "南昌", latitude: 22.3267, longitude: 114.1534, lines: ["TCL", "TML"]),
        StationMeta(code: "SSP", nameEN: "Sham Shui Po", nameTC: "深水埗", latitude: 22.3308, longitude: 114.1622, lines: ["TWL"]),
        StationMeta(code: "CSW", nameEN: "Cheung Sha Wan", nameTC: "長沙灣", latitude: 22.3354, longitude: 114.1564, lines: ["TWL"]),
        StationMeta(code: "LCK", nameEN: "Lai Chi Kok", nameTC: "荔枝角", latitude: 22.3374, longitude: 114.1483, lines: ["TWL"]),
        StationMeta(code: "MEF", nameEN: "Mei Foo", nameTC: "美孚", latitude: 22.3381, longitude: 114.1376, lines: ["TWL", "TML"]),
        StationMeta(code: "LAK", nameEN: "Lai King", nameTC: "荔景", latitude: 22.3484, longitude: 114.1261, lines: ["TWL", "TCL"]),
        StationMeta(code: "KWF", nameEN: "Kwai Fong", nameTC: "葵芳", latitude: 22.3568, longitude: 114.1279, lines: ["TWL"]),
        StationMeta(code: "KWH", nameEN: "Kwai Hing", nameTC: "葵興", latitude: 22.3633, longitude: 114.1312, lines: ["TWL"]),
        StationMeta(code: "TWH", nameEN: "Tai Wo Hau", nameTC: "大窩口", latitude: 22.3708, longitude: 114.1251, lines: ["TWL"]),
        StationMeta(code: "TSW", nameEN: "Tsuen Wan", nameTC: "荃灣", latitude: 22.3737, longitude: 114.1178, lines: ["TWL"]),

        // Kwun Tong Line & East Kowloon
        StationMeta(code: "WHA", nameEN: "Whampoa", nameTC: "黃埔", latitude: 22.3050, longitude: 114.1895, lines: ["KTL"]),
        StationMeta(code: "HOM", nameEN: "Ho Man Tin", nameTC: "何文田", latitude: 22.3091, longitude: 114.1828, lines: ["KTL", "TML"]),
        StationMeta(code: "HUH", nameEN: "Hung Hom", nameTC: "紅磡", latitude: 22.3029, longitude: 114.1816, lines: ["EAL", "TML"]),
        StationMeta(code: "SKM", nameEN: "Shek Kip Mei", nameTC: "石硤尾", latitude: 22.3319, longitude: 114.1686, lines: ["KTL"]),
        StationMeta(code: "KOT", nameEN: "Kowloon Tong", nameTC: "九龍塘", latitude: 22.3369, longitude: 114.1761, lines: ["KTL", "EAL"]),
        StationMeta(code: "LOF", nameEN: "Lok Fu", nameTC: "樂富", latitude: 22.3381, longitude: 114.1872, lines: ["KTL"]),
        StationMeta(code: "WTS", nameEN: "Wong Tai Sin", nameTC: "黃大仙", latitude: 22.3418, longitude: 114.1939, lines: ["KTL"]),
        StationMeta(code: "DIH", nameEN: "Diamond Hill", nameTC: "鑽石山", latitude: 22.3401, longitude: 114.2016, lines: ["KTL", "TML"]),
        StationMeta(code: "CHH", nameEN: "Choi Hung", nameTC: "彩虹", latitude: 22.3348, longitude: 114.2089, lines: ["KTL"]),
        StationMeta(code: "KOB", nameEN: "Kowloon Bay", nameTC: "九龍灣", latitude: 22.3235, longitude: 114.2141, lines: ["KTL"]),
        StationMeta(code: "NTK", nameEN: "Ngau Tau Kok", nameTC: "牛頭角", latitude: 22.3154, longitude: 114.2191, lines: ["KTL"]),
        StationMeta(code: "KWT", nameEN: "Kwun Tong", nameTC: "觀塘", latitude: 22.3122, longitude: 114.2264, lines: ["KTL"]),
        StationMeta(code: "LAT", nameEN: "Lam Tin", nameTC: "藍田", latitude: 22.3066, longitude: 114.2330, lines: ["KTL"]),
        StationMeta(code: "YAT", nameEN: "Yau Tong", nameTC: "油塘", latitude: 22.2977, longitude: 114.2374, lines: ["KTL", "TKL"]),
        StationMeta(code: "TIK", nameEN: "Tiu Keng Leng", nameTC: "調景嶺", latitude: 22.3041, longitude: 114.2525, lines: ["KTL", "TKL"]),

        // Tseung Kwan O Line
        StationMeta(code: "TKO", nameEN: "Tseung Kwan O", nameTC: "將軍澳", latitude: 22.3075, longitude: 114.2600, lines: ["TKL"]),
        StationMeta(code: "HAH", nameEN: "Hang Hau", nameTC: "坑口", latitude: 22.3156, longitude: 114.2644, lines: ["TKL"]),
        StationMeta(code: "POA", nameEN: "Po Lam", nameTC: "寶琳", latitude: 22.3225, longitude: 114.2581, lines: ["TKL"]),
        StationMeta(code: "LHP", nameEN: "LOHAS Park", nameTC: "康城", latitude: 22.2958, longitude: 114.2689, lines: ["TKL"]),

        // East Rail Line & New Territories East
        StationMeta(code: "TAW", nameEN: "Tai Wai", nameTC: "大圍", latitude: 22.3730, longitude: 114.1786, lines: ["EAL", "TML"]),
        StationMeta(code: "SHT", nameEN: "Sha Tin", nameTC: "沙田", latitude: 22.3825, longitude: 114.1875, lines: ["EAL"]),
        StationMeta(code: "FOT", nameEN: "Fo Tan", nameTC: "火炭", latitude: 22.3953, longitude: 114.1983, lines: ["EAL"]),
        StationMeta(code: "UNI", nameEN: "University", nameTC: "大學", latitude: 22.4133, longitude: 114.2102, lines: ["EAL"]),
        StationMeta(code: "TAP", nameEN: "Tai Po Market", nameTC: "大埔墟", latitude: 22.4446, longitude: 114.1704, lines: ["EAL"]),
        StationMeta(code: "TWO", nameEN: "Tai Wo", nameTC: "太和", latitude: 22.4510, longitude: 114.1612, lines: ["EAL"]),
        StationMeta(code: "FAN", nameEN: "Fanling", nameTC: "粉嶺", latitude: 22.4921, longitude: 114.1387, lines: ["EAL"]),
        StationMeta(code: "SHS", nameEN: "Sheung Shui", nameTC: "上水", latitude: 22.5011, longitude: 114.1280, lines: ["EAL"]),
        StationMeta(code: "LOW", nameEN: "Lo Wu", nameTC: "羅湖", latitude: 22.5284, longitude: 114.1132, lines: ["EAL"]),
        StationMeta(code: "LMC", nameEN: "Lok Ma Chau", nameTC: "落馬洲", latitude: 22.5145, longitude: 114.0658, lines: ["EAL"]),

        // Tuen Ma Line (Kowloon East & NT West)
        StationMeta(code: "TKW", nameEN: "To Kwa Wan", nameTC: "土瓜灣", latitude: 22.3173, longitude: 114.1876, lines: ["TML"]),
        StationMeta(code: "SUW", nameEN: "Sung Wong Toi", nameTC: "宋皇臺", latitude: 22.3260, longitude: 114.1912, lines: ["TML"]),
        StationMeta(code: "KAT", nameEN: "Kai Tak", nameTC: "啟德", latitude: 22.3304, longitude: 114.1995, lines: ["TML"]),
        StationMeta(code: "HIK", nameEN: "Hin Keng", nameTC: "顯徑", latitude: 22.3642, longitude: 114.1705, lines: ["TML"]),
        StationMeta(code: "CKT", nameEN: "Che Kung Temple", nameTC: "車公廟", latitude: 22.3746, longitude: 114.1862, lines: ["TML"]),
        StationMeta(code: "STW", nameEN: "Sha Tin Wai", nameTC: "沙田圍", latitude: 22.3772, longitude: 114.1950, lines: ["TML"]),
        StationMeta(code: "CIO", nameEN: "City One", nameTC: "第一城", latitude: 22.3828, longitude: 114.2036, lines: ["TML"]),
        StationMeta(code: "SHM", nameEN: "Shek Mun", nameTC: "石門", latitude: 22.3879, longitude: 114.2084, lines: ["TML"]),
        StationMeta(code: "TSH", nameEN: "Tai Shui Hang", nameTC: "大水坑", latitude: 22.4089, longitude: 114.2231, lines: ["TML"]),
        StationMeta(code: "HEO", nameEN: "Heng On", nameTC: "恆安", latitude: 22.4176, longitude: 114.2259, lines: ["TML"]),
        StationMeta(code: "MOS", nameEN: "Ma On Shan", nameTC: "馬鞍山", latitude: 22.4248, longitude: 114.2316, lines: ["TML"]),
        StationMeta(code: "WKS", nameEN: "Wu Kai Sha", nameTC: "烏溪沙", latitude: 22.4290, longitude: 114.2437, lines: ["TML"]),
        StationMeta(code: "TWW", nameEN: "Tsuen Wan West", nameTC: "荃灣西", latitude: 22.3685, longitude: 114.1097, lines: ["TML"]),
        StationMeta(code: "KSR", nameEN: "Kam Sheung Road", nameTC: "錦上路", latitude: 22.4348, longitude: 114.0633, lines: ["TML"]),
        StationMeta(code: "YUL", nameEN: "Yuen Long", nameTC: "元朗", latitude: 22.4460, longitude: 114.0352, lines: ["TML"]),
        StationMeta(code: "LOP", nameEN: "Long Ping", nameTC: "朗屏", latitude: 22.4478, longitude: 114.0252, lines: ["TML"]),
        StationMeta(code: "TIS", nameEN: "Tin Shui Wai", nameTC: "天水圍", latitude: 22.4481, longitude: 114.0048, lines: ["TML"]),
        StationMeta(code: "SIH", nameEN: "Siu Hong", nameTC: "兆康", latitude: 22.4119, longitude: 113.9788, lines: ["TML"]),
        StationMeta(code: "TUM", nameEN: "Tuen Mun", nameTC: "屯門", latitude: 22.3953, longitude: 113.9731, lines: ["TML"]),

        // Tung Chung / Airport Express / Disneyland
        StationMeta(code: "TSY", nameEN: "Tsing Yi", nameTC: "青衣", latitude: 22.3585, longitude: 114.1070, lines: ["AEL", "TCL"]),
        StationMeta(code: "SUN", nameEN: "Sunny Bay", nameTC: "欣澳", latitude: 22.3316, longitude: 114.0289, lines: ["TCL", "DRL"]),
        StationMeta(code: "DIS", nameEN: "Disneyland Resort", nameTC: "迪士尼", latitude: 22.3156, longitude: 114.0450, lines: ["DRL"]),
        StationMeta(code: "TUC", nameEN: "Tung Chung", nameTC: "東涌", latitude: 22.2892, longitude: 113.9415, lines: ["TCL"]),
        StationMeta(code: "AIR", nameEN: "Airport", nameTC: "機場", latitude: 22.3160, longitude: 113.9367, lines: ["AEL"]),
        StationMeta(code: "AWE", nameEN: "AsiaWorld-Expo", nameTC: "博覽館", latitude: 22.3216, longitude: 113.9410, lines: ["AEL"])
    ]

    public static let byCode: [String: StationMeta] = Dictionary(
        uniqueKeysWithValues: stations.map { ($0.code, $0) }
    )

    public static var busStops: [BusStop] {
        stations.map {
            BusStop(
                stopId: $0.code,
                busOperator: .mtr,
                nameEN: $0.nameEN,
                nameTC: $0.nameTC,
                latitude: $0.latitude,
                longitude: $0.longitude
            )
        }
    }

    public static func localizedStationName(_ code: String, isTraditionalChinese: Bool) -> String {
        guard let meta = byCode[code] else { return code }
        return isTraditionalChinese ? meta.nameTC : meta.nameEN
    }
}
