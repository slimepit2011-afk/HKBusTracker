import CoreLocation
import Foundation

/// Metadata for a single Hong Kong MTR station exit (`出口`).
public struct MTRExitInfo: Codable, Hashable, Sendable {
    public let stationCode: String
    public let exitCode: String
    public let landmarkEN: String
    public let landmarkTC: String
    public let latitude: Double
    public let longitude: Double
    /// Physical platform position from `0.0` (UP terminus end) to `1.0` (DOWN terminus end).
    public let platformPosition: Double
    public var distanceMeters: Double?

    public init(
        stationCode: String,
        exitCode: String,
        landmarkEN: String,
        landmarkTC: String,
        latitude: Double,
        longitude: Double,
        platformPosition: Double,
        distanceMeters: Double? = nil
    ) {
        self.stationCode = stationCode
        self.exitCode = exitCode
        self.landmarkEN = landmarkEN
        self.landmarkTC = landmarkTC
        self.latitude = latitude
        self.longitude = longitude
        self.platformPosition = platformPosition
        self.distanceMeters = distanceMeters
    }

    public var localizedLandmark: String {
        if LocalizationHelper.isTraditionalChinese, !landmarkTC.isEmpty { return landmarkTC }
        return landmarkEN.isEmpty ? landmarkTC : landmarkEN
    }

    public var shortTitle: String {
        LocalizationHelper.text(en: "Exit \(exitCode)", tc: "\(exitCode) 出口")
    }
}

/// Direction-aware best MTR train car / carriage (`最佳車廂 / 第X卡`) recommendation.
public struct MTRCarriageAdvice: Codable, Hashable, Sendable {
    public let totalCars: Int
    /// 1-indexed from the **front** of the train in the passenger's travel direction (`1` = front car).
    public let recommendedCars: [Int]
    public let zoneEN: String
    public let zoneTC: String
    public let reasonEN: String
    public let reasonTC: String
    /// Non-nil for East Rail Line (`4` = First Class carriage).
    public let firstClassCar: Int?
    public let exitInfo: MTRExitInfo?

    public var localizedZone: String {
        LocalizationHelper.isTraditionalChinese ? zoneTC : zoneEN
    }

    public var localizedReason: String {
        LocalizationHelper.isTraditionalChinese ? reasonTC : reasonEN
    }

    public var shortCarLabel: String {
        guard let first = recommendedCars.first, let last = recommendedCars.last else { return "" }
        if first == last {
            return LocalizationHelper.text(en: "Car \(first)", tc: "第 \(first) 卡")
        }
        return LocalizationHelper.text(en: "Car \(first)–\(last)", tc: "第 \(first)–\(last) 卡")
    }

    public var fullInstruction: String {
        LocalizationHelper.text(
            en: "Board \(shortCarLabel) (\(zoneEN)) — \(reasonEN)",
            tc: "建議上 \(shortCarLabel)（\(zoneTC)）— \(reasonTC)"
        )
    }
}

/// Directory of real Hong Kong MTR station exits, ordered line topologies, train lengths,
/// and interchange platform positions for computing the fastest carriage (`最佳車廂`) & exit (`出口`).
public enum MTRExitAndCarriageDirectory {
    /// Total passenger cars per trainset by MTR line code.
    public static let lineCarCounts: [String: Int] = [
        "TWL": 8,
        "ISL": 8,
        "KTL": 8,
        "TML": 8,
        "EAL": 9, // 9-car R-Train (Car 4 First Class)
        "TCL": 8,
        "TKL": 8,
        "SIL": 3,
        "AEL": 8,
        "DRL": 4
    ]

    /// Ordered station sequences from **DOWN terminus (`index 0`) -> UP terminus (`index N-1`)**
    /// matching MTR's official UP/DOWN direction convention.
    public static let lineStationOrder: [String: [String]] = [
        "TWL": ["CEN", "ADM", "TST", "JOR", "YMT", "MOK", "PRE", "SSP", "CSW", "LCK", "MEF", "LAK", "KWF", "KWH", "TWH", "TSW"],
        "ISL": ["KET", "HKU", "SYP", "SHW", "CEN", "ADM", "WAC", "CAB", "TIH", "FOH", "NOP", "QUB", "TAK", "SWH", "SKW", "HFC", "CHW"],
        "KTL": ["WHA", "HOM", "YMT", "MOK", "PRE", "SKM", "KOT", "LOF", "WTS", "DIH", "CHH", "KOB", "NTK", "KWT", "LAT", "YAT", "TIK"],
        "TML": ["TUM", "SIH", "TIS", "LOP", "YUL", "KSR", "TWW", "MEF", "NAC", "AUS", "ETS", "HUH", "HOM", "TKW", "SUW", "KAT", "DIH", "HIK", "TAW", "CKT", "STW", "CIO", "SHM", "TSH", "HEO", "MOS", "WKS"],
        "EAL": ["ADM", "EXC", "HUH", "MKK", "KOT", "TAW", "SHT", "FOT", "UNI", "TAP", "TWO", "FAN", "SHS", "LOW"],
        "TCL": ["HOK", "KOW", "OLY", "NAC", "LAK", "TSY", "SUN", "TUC"],
        "TKL": ["NOP", "QUB", "YAT", "TIK", "TKO", "HAH", "POA"],
        "SIL": ["ADM", "OCP", "WCH", "LET", "SOH"],
        "AEL": ["HOK", "KOW", "TSY", "AIR", "AWE"],
        "DRL": ["SUN", "DIS"]
    ]

    /// Platform position (`0.0` = UP-end, `0.5` = middle, `1.0` = DOWN-end) of the fastest escalator/transfer passage
    /// from `fromLine` to `toLine` at `stationCode`.
    public static let interchangePositions: [String: Double] = [
        // Admiralty (TWL/ISL/EAL/SIL)
        "ADM:TWL>ISL": 0.50, "ADM:ISL>TWL": 0.50,
        "ADM:TWL>EAL": 0.25, "ADM:EAL>TWL": 0.65,
        "ADM:ISL>EAL": 0.25, "ADM:EAL>ISL": 0.65,
        "ADM:TWL>SIL": 0.72, "ADM:SIL>TWL": 0.50,
        "ADM:ISL>SIL": 0.72, "ADM:SIL>ISL": 0.50,
        "ADM:EAL>SIL": 0.75, "ADM:SIL>EAL": 0.30,
        // Mong Kok / Prince Edward / Yau Ma Tei (cross-platform!)
        "MOK:TWL>KTL": 0.50, "MOK:KTL>TWL": 0.50,
        "PRE:TWL>KTL": 0.50, "PRE:KTL>TWL": 0.50,
        "YMT:TWL>KTL": 0.35, "YMT:KTL>TWL": 0.45,
        // Kowloon Tong (KTL <-> EAL)
        "KOT:KTL>EAL": 0.22, "KOT:EAL>KTL": 0.80,
        // Diamond Hill (KTL <-> TML)
        "DIH:KTL>TML": 0.42, "DIH:TML>KTL": 0.58,
        // Tai Wai (EAL <-> TML)
        "TAW:EAL>TML": 0.52, "TAW:TML>EAL": 0.45,
        // Hung Hom (EAL <-> TML)
        "HUH:EAL>TML": 0.50, "HUH:TML>EAL": 0.50,
        // Ho Man Tin (KTL <-> TML)
        "HOM:KTL>TML": 0.48, "HOM:TML>KTL": 0.50,
        // Nam Cheong (TCL <-> TML)
        "NAC:TCL>TML": 0.55, "NAC:TML>TCL": 0.45,
        // Mei Foo (TWL <-> TML)
        "MEF:TWL>TML": 0.15, "MEF:TML>TWL": 0.82,
        // Lai King (TWL <-> TCL)
        "LAK:TWL>TCL": 0.50, "LAK:TCL>TWL": 0.50,
        // North Point & Quarry Bay (ISL <-> TKL)
        "NOP:ISL>TKL": 0.50, "NOP:TKL>ISL": 0.50,
        "QUB:ISL>TKL": 0.80, "QUB:TKL>ISL": 0.22,
        // Yau Tong & Tiu Keng Leng (KTL <-> TKL)
        "YAT:KTL>TKL": 0.50, "YAT:TKL>KTL": 0.50,
        "TIK:KTL>TKL": 0.50, "TIK:TKL>KTL": 0.50,
        // Central <-> Hong Kong
        "CEN:TWL>TCL": 0.22, "CEN:ISL>TCL": 0.20,
        "HOK:TCL>TWL": 0.78, "HOK:TCL>ISL": 0.78,
        // Tsim Sha Tsui <-> East TST
        "TST:TWL>TML": 0.85, "ETS:TML>TWL": 0.15,
        // Sunny Bay (TCL <-> DRL)
        "SUN:TCL>DRL": 0.50, "SUN:DRL>TCL": 0.50,
        // Tsing Yi (TCL <-> AEL)
        "TSY:TCL>AEL": 0.50, "TSY:AEL>TCL": 0.50
    ]

    /// Key real Hong Kong MTR station exits with accurate GPS coordinates and platform positions.
    public static let exitsByStation: [String: [MTRExitInfo]] = [
        "CEN": [
            MTRExitInfo(stationCode: "CEN", exitCode: "A", landmarkEN: "Exchange Square / Central Piers", landmarkTC: "交易廣場 / 中環碼頭", latitude: 22.2830, longitude: 114.1576, platformPosition: 0.18),
            MTRExitInfo(stationCode: "CEN", exitCode: "C", landmarkEN: "Des Voeux Rd Central / Pottinger St", landmarkTC: "德輔道中 / 砵典乍街", latitude: 22.2825, longitude: 114.1570, platformPosition: 0.35),
            MTRExitInfo(stationCode: "CEN", exitCode: "D2", landmarkEN: "Theatre Lane / Lan Kwai Fong", landmarkTC: "戲院里 / 蘭桂坊", latitude: 22.2815, longitude: 114.1566, platformPosition: 0.52),
            MTRExitInfo(stationCode: "CEN", exitCode: "G", landmarkEN: "The Landmark", landmarkTC: "置地廣場", latitude: 22.2812, longitude: 114.1585, platformPosition: 0.65),
            MTRExitInfo(stationCode: "CEN", exitCode: "J2", landmarkEN: "Peak Tram / Bank of China", landmarkTC: "山頂纜車 / 中銀大廈", latitude: 22.2804, longitude: 114.1605, platformPosition: 0.86),
            MTRExitInfo(stationCode: "CEN", exitCode: "K", landmarkEN: "Statue Square / HSBC", landmarkTC: "皇后像廣場 / 滙豐總行", latitude: 22.2808, longitude: 114.1597, platformPosition: 0.78)
        ],
        "HOK": [
            MTRExitInfo(stationCode: "HOK", exitCode: "A1", landmarkEN: "ifc Mall / Central Ferry Piers", landmarkTC: "國際金融中心商場 / 中環碼頭", latitude: 22.2856, longitude: 114.1588, platformPosition: 0.25),
            MTRExitInfo(stationCode: "HOK", exitCode: "C", landmarkEN: "Exchange Square Bus Terminus", landmarkTC: "交易廣場巴士總站", latitude: 22.2840, longitude: 114.1579, platformPosition: 0.55),
            MTRExitInfo(stationCode: "HOK", exitCode: "F", landmarkEN: "ifc Mall (Finance St)", landmarkTC: "國際金融中心 (金融街)", latitude: 22.2852, longitude: 114.1576, platformPosition: 0.72)
        ],
        "ADM": [
            MTRExitInfo(stationCode: "ADM", exitCode: "A", landmarkEN: "Admiralty Centre / Drake St", landmarkTC: "海富中心 / 德立街", latitude: 22.2797, longitude: 114.1650, platformPosition: 0.20),
            MTRExitInfo(stationCode: "ADM", exitCode: "B", landmarkEN: "Lippo Centre / Queensway", landmarkTC: "力寶中心 / 金鐘道", latitude: 22.2794, longitude: 114.1636, platformPosition: 0.45),
            MTRExitInfo(stationCode: "ADM", exitCode: "C1", landmarkEN: "Queensway Plaza / United Centre", landmarkTC: "金鐘廊 / 統一中心", latitude: 22.2785, longitude: 114.1647, platformPosition: 0.58),
            MTRExitInfo(stationCode: "ADM", exitCode: "F", landmarkEN: "Pacific Place", landmarkTC: "太古廣場", latitude: 22.2775, longitude: 114.1655, platformPosition: 0.80)
        ],
        "WAC": [
            MTRExitInfo(stationCode: "WAC", exitCode: "A5", landmarkEN: "HKCEC / Wan Chai Pier", landmarkTC: "會展 / 灣仔碼頭", latitude: 22.2786, longitude: 114.1740, platformPosition: 0.28),
            MTRExitInfo(stationCode: "WAC", exitCode: "B1", landmarkEN: "Johnston Rd / Southorn", landmarkTC: "莊士敦道 / 修頓球場", latitude: 22.2773, longitude: 114.1725, platformPosition: 0.55),
            MTRExitInfo(stationCode: "WAC", exitCode: "D", landmarkEN: "Lee Tung Avenue", landmarkTC: "利東街", latitude: 22.2768, longitude: 114.1717, platformPosition: 0.78)
        ],
        "EXC": [
            MTRExitInfo(stationCode: "EXC", exitCode: "A1", landmarkEN: "Harbour Rd / Wan Chai Pier", landmarkTC: "港灣道 / 灣仔碼頭", latitude: 22.2825, longitude: 114.1758, platformPosition: 0.30),
            MTRExitInfo(stationCode: "EXC", exitCode: "B3", landmarkEN: "HKCEC / Fleming Rd", landmarkTC: "香港會議展覽中心 / 菲林明道", latitude: 22.2810, longitude: 114.1746, platformPosition: 0.70)
        ],
        "CAB": [
            MTRExitInfo(stationCode: "CAB", exitCode: "A", landmarkEN: "Times Square", landmarkTC: "時代廣場", latitude: 22.2787, longitude: 114.1823, platformPosition: 0.16),
            MTRExitInfo(stationCode: "CAB", exitCode: "B", landmarkEN: "Hennessy Rd / Tram", landmarkTC: "軒尼詩道 / 電車站", latitude: 22.2800, longitude: 114.1841, platformPosition: 0.42),
            MTRExitInfo(stationCode: "CAB", exitCode: "D1", landmarkEN: "SOGO / Lockhart Rd", landmarkTC: "崇光百貨 / 駱克道", latitude: 22.2805, longitude: 114.1852, platformPosition: 0.56),
            MTRExitInfo(stationCode: "CAB", exitCode: "E", landmarkEN: "Victoria Park / Paterson St", landmarkTC: "維多利亞公園 / 百德新街", latitude: 22.2808, longitude: 114.1862, platformPosition: 0.74),
            MTRExitInfo(stationCode: "CAB", exitCode: "F1", landmarkEN: "Hysan Place", landmarkTC: "希慎廣場", latitude: 22.2798, longitude: 114.1836, platformPosition: 0.32)
        ],
        "TIH": [
            MTRExitInfo(stationCode: "TIH", exitCode: "A1", landmarkEN: "Electric Rd / King's Rd", landmarkTC: "電氣道 / 英皇道", latitude: 22.2828, longitude: 114.1916, platformPosition: 0.45),
            MTRExitInfo(stationCode: "TIH", exitCode: "B", landmarkEN: "Tin Hau Temple Rd / Causeway Rd", landmarkTC: "天后廟道 / 高士威道", latitude: 22.2822, longitude: 114.1919, platformPosition: 0.75)
        ],
        "FOH": [
            MTRExitInfo(stationCode: "FOH", exitCode: "A", landmarkEN: "Oil St / Harbourfront", landmarkTC: "油街 / 海濱", latitude: 22.2883, longitude: 114.1939, platformPosition: 0.42),
            MTRExitInfo(stationCode: "FOH", exitCode: "B", landmarkEN: "King's Rd", landmarkTC: "英皇道", latitude: 22.2877, longitude: 114.1942, platformPosition: 0.70)
        ],
        "NOP": [
            MTRExitInfo(stationCode: "NOP", exitCode: "A1", landmarkEN: "North Point Pier / Java Rd", landmarkTC: "北角碼頭 / 渣華道", latitude: 22.2921, longitude: 114.2005, platformPosition: 0.35),
            MTRExitInfo(stationCode: "NOP", exitCode: "B1", landmarkEN: "King's Rd / Chun Yeung St", landmarkTC: "英皇道 / 春秧街", latitude: 22.2908, longitude: 114.2000, platformPosition: 0.68)
        ],
        "QUB": [
            MTRExitInfo(stationCode: "QUB", exitCode: "A", landmarkEN: "Taikoo Place", landmarkTC: "太古坊", latitude: 22.2876, longitude: 114.2106, platformPosition: 0.30),
            MTRExitInfo(stationCode: "QUB", exitCode: "C", landmarkEN: "Model Lane / Hoi Chak St", landmarkTC: "模範里 / 海澤街", latitude: 22.2886, longitude: 114.2091, platformPosition: 0.72)
        ],
        "TAK": [
            MTRExitInfo(stationCode: "TAK", exitCode: "D2", landmarkEN: "Cityplaza", landmarkTC: "太古城中心", latitude: 22.2856, longitude: 114.2171, platformPosition: 0.32),
            MTRExitInfo(stationCode: "TAK", exitCode: "B", landmarkEN: "Kornhill Plaza", landmarkTC: "康怡廣場", latitude: 22.2842, longitude: 114.2160, platformPosition: 0.70)
        ],
        "TST": [
            MTRExitInfo(stationCode: "TST", exitCode: "A1", landmarkEN: "Haiphong Rd / Kowloon Park", landmarkTC: "海防道 / 九龍公園", latitude: 22.2981, longitude: 114.1719, platformPosition: 0.25),
            MTRExitInfo(stationCode: "TST", exitCode: "B2", landmarkEN: "Cameron Rd / Science Museum", landmarkTC: "金馬倫道 / 科學館", latitude: 22.2991, longitude: 114.1726, platformPosition: 0.14),
            MTRExitInfo(stationCode: "TST", exitCode: "C1", landmarkEN: "iSQUARE / Peking Rd", landmarkTC: "國際廣場 / 北京道", latitude: 22.2966, longitude: 114.1720, platformPosition: 0.56),
            MTRExitInfo(stationCode: "TST", exitCode: "E", landmarkEN: "Middle Rd / K11 MUSEA", landmarkTC: "中間道 / K11 MUSEA", latitude: 22.2957, longitude: 114.1728, platformPosition: 0.78),
            MTRExitInfo(stationCode: "TST", exitCode: "L5", landmarkEN: "Star Ferry / Harbour City", landmarkTC: "天星碼頭 / 海港城", latitude: 22.2953, longitude: 114.1705, platformPosition: 0.88)
        ],
        "ETS": [
            MTRExitInfo(stationCode: "ETS", exitCode: "J2", landmarkEN: "K11 MUSEA / Avenue of Stars", landmarkTC: "K11 MUSEA / 星光大道", latitude: 22.2943, longitude: 114.1749, platformPosition: 0.35),
            MTRExitInfo(stationCode: "ETS", exitCode: "K", landmarkEN: "Middle Rd / Bus Terminus", landmarkTC: "中間道 / 巴士總站", latitude: 22.2958, longitude: 114.1737, platformPosition: 0.62),
            MTRExitInfo(stationCode: "ETS", exitCode: "P2", landmarkEN: "Tsim Sha Tsui East / Chatham Rd", landmarkTC: "尖東 / 漆咸道南", latitude: 22.2962, longitude: 114.1768, platformPosition: 0.18)
        ],
        "JOR": [
            MTRExitInfo(stationCode: "JOR", exitCode: "A", landmarkEN: "Jordan Rd / Temple St", landmarkTC: "佐敦道 / 廟街", latitude: 22.3052, longitude: 114.1714, platformPosition: 0.25),
            MTRExitInfo(stationCode: "JOR", exitCode: "B1", landmarkEN: "Queen Elizabeth Hospital", landmarkTC: "伊利沙伯醫院", latitude: 22.3054, longitude: 114.1722, platformPosition: 0.40),
            MTRExitInfo(stationCode: "JOR", exitCode: "D", landmarkEN: "Austin Rd / Kowloon Park", landmarkTC: "柯士甸道 / 九龍公園", latitude: 22.3036, longitude: 114.1719, platformPosition: 0.80)
        ],
        "YMT": [
            MTRExitInfo(stationCode: "YMT", exitCode: "A1", landmarkEN: "Waterloo Rd / Dundas St", landmarkTC: "窩打老道 / 登打士街", latitude: 22.3137, longitude: 114.1705, platformPosition: 0.22),
            MTRExitInfo(stationCode: "YMT", exitCode: "C", landmarkEN: "Man Ming Lane / Temple St", landmarkTC: "文明里 / 廟街", latitude: 22.3125, longitude: 114.1705, platformPosition: 0.72)
        ],
        "MOK": [
            MTRExitInfo(stationCode: "MOK", exitCode: "B3", landmarkEN: "Mong Kok Rd / MOKO / East", landmarkTC: "旺角道 / 新世紀廣場", latitude: 22.3204, longitude: 114.1695, platformPosition: 0.18),
            MTRExitInfo(stationCode: "MOK", exitCode: "C3", landmarkEN: "Langham Place / Argyle St", landmarkTC: "朗豪坊 / 亞皆老街", latitude: 22.3189, longitude: 114.1684, platformPosition: 0.50),
            MTRExitInfo(stationCode: "MOK", exitCode: "D3", landmarkEN: "Argyle St / Ladies' Market", landmarkTC: "亞皆老街 / 女人街", latitude: 22.3193, longitude: 114.1701, platformPosition: 0.48),
            MTRExitInfo(stationCode: "MOK", exitCode: "E2", landmarkEN: "Bank Centre / Sai Yeung Choi St", landmarkTC: "銀行中心 / 西洋菜南街", latitude: 22.3177, longitude: 114.1697, platformPosition: 0.82)
        ],
        "MKK": [
            MTRExitInfo(stationCode: "MKK", exitCode: "B", landmarkEN: "Prince Edward Rd West / La Salle", landmarkTC: "太子道西 / 喇沙書院", latitude: 22.3233, longitude: 114.1731, platformPosition: 0.25),
            MTRExitInfo(stationCode: "MKK", exitCode: "D", landmarkEN: "MOKO / Argyle St", landmarkTC: "新世紀廣場 / 亞皆老街", latitude: 22.3216, longitude: 114.1726, platformPosition: 0.65)
        ],
        "PRE": [
            MTRExitInfo(stationCode: "PRE", exitCode: "A", landmarkEN: "Playing Field Rd", landmarkTC: "運動場道", latitude: 22.3254, longitude: 114.1680, platformPosition: 0.20),
            MTRExitInfo(stationCode: "PRE", exitCode: "B2", landmarkEN: "Flower Market Rd", landmarkTC: "花墟道", latitude: 22.3249, longitude: 114.1691, platformPosition: 0.35),
            MTRExitInfo(stationCode: "PRE", exitCode: "E", landmarkEN: "Nathan Rd / Arran St", landmarkTC: "彌敦道 / 鴉蘭街", latitude: 22.3232, longitude: 114.1684, platformPosition: 0.78)
        ],
        "KOW": [
            MTRExitInfo(stationCode: "KOW", exitCode: "C1", landmarkEN: "Elements / West Kowloon Station", landmarkTC: "圓方 / 西九龍站", latitude: 22.3046, longitude: 114.1618, platformPosition: 0.50),
            MTRExitInfo(stationCode: "KOW", exitCode: "E", landmarkEN: "West Kowloon Cultural District", landmarkTC: "西九文化區", latitude: 22.3025, longitude: 114.1592, platformPosition: 0.80)
        ],
        "NAC": [
            MTRExitInfo(stationCode: "NAC", exitCode: "A", landmarkEN: "V Walk / Sham Mong Rd", landmarkTC: "V Walk / 深旺道", latitude: 22.3267, longitude: 114.1538, platformPosition: 0.55),
            MTRExitInfo(stationCode: "NAC", exitCode: "C", landmarkEN: "Lin Cheung Rd / Hoi Ying Estate", landmarkTC: "連翔道 / 海盈邨", latitude: 22.3263, longitude: 114.1524, platformPosition: 0.25)
        ],
        "SSP": [
            MTRExitInfo(stationCode: "SSP", exitCode: "B2", landmarkEN: "Apliu St / Golden Computer", landmarkTC: "鴨寮街 / 黃金電腦商場", latitude: 22.3304, longitude: 114.1623, platformPosition: 0.65),
            MTRExitInfo(stationCode: "SSP", exitCode: "D2", landmarkEN: "Fuk Wa St / Dragon Centre", landmarkTC: "福華街 / 西九龍中心", latitude: 22.3314, longitude: 114.1616, platformPosition: 0.28)
        ],
        "MEF": [
            MTRExitInfo(stationCode: "MEF", exitCode: "A", landmarkEN: "Mei Foo Bus Terminus", landmarkTC: "美孚巴士總站", latitude: 22.3372, longitude: 114.1379, platformPosition: 0.30),
            MTRExitInfo(stationCode: "MEF", exitCode: "D", landmarkEN: "Lai Chi Kok Park", landmarkTC: "荔枝角公園", latitude: 22.3388, longitude: 114.1371, platformPosition: 0.72)
        ],
        "KWF": [
            MTRExitInfo(stationCode: "KWF", exitCode: "E", landmarkEN: "Metroplaza / Kwai Shing", landmarkTC: "新都會廣場 / 葵盛", latitude: 22.3574, longitude: 114.1269, platformPosition: 0.45),
            MTRExitInfo(stationCode: "KWF", exitCode: "A", landmarkEN: "Kwai Fong Estate", landmarkTC: "葵芳邨", latitude: 22.3563, longitude: 114.1286, platformPosition: 0.70)
        ],
        "TSW": [
            MTRExitInfo(stationCode: "TSW", exitCode: "A", landmarkEN: "Bus Terminus / Discovery Park", landmarkTC: "巴士總站 / 愉景新城", latitude: 22.3741, longitude: 114.1170, platformPosition: 0.30),
            MTRExitInfo(stationCode: "TSW", exitCode: "B", landmarkEN: "Kolour / Castle Peak Rd", landmarkTC: "千色匯 / 青山公路", latitude: 22.3733, longitude: 114.1186, platformPosition: 0.72)
        ],
        "HUH": [
            MTRExitInfo(stationCode: "HUH", exitCode: "A1", landmarkEN: "Cross-Harbour Tunnel Bus Stop", landmarkTC: "紅隧巴士轉車站", latitude: 22.3027, longitude: 114.1810, platformPosition: 0.45),
            MTRExitInfo(stationCode: "HUH", exitCode: "C2", landmarkEN: "Coliseum / Whampoa", landmarkTC: "香港體育館 / 黃埔", latitude: 22.3022, longitude: 114.1825, platformPosition: 0.72),
            MTRExitInfo(stationCode: "HUH", exitCode: "D1", landmarkEN: "PolyU / Footbridge", landmarkTC: "香港理工大學 / 行人天橋", latitude: 22.3037, longitude: 114.1806, platformPosition: 0.25)
        ],
        "HOM": [
            MTRExitInfo(stationCode: "HOM", exitCode: "A3", landmarkEN: "Chatham Rd / PolyU", landmarkTC: "漆咸道北 / 理大", latitude: 22.3082, longitude: 114.1824, platformPosition: 0.32),
            MTRExitInfo(stationCode: "HOM", exitCode: "B1", landmarkEN: "Chung Hau St / Ho Man Tin Estate", landmarkTC: "忠孝街 / 何文田邨", latitude: 22.3099, longitude: 114.1825, platformPosition: 0.68)
        ],
        "KOT": [
            MTRExitInfo(stationCode: "KOT", exitCode: "C2", landmarkEN: "Festival Walk / CityU", landmarkTC: "又一城 / 城大", latitude: 22.3372, longitude: 114.1749, platformPosition: 0.48),
            MTRExitInfo(stationCode: "KOT", exitCode: "D", landmarkEN: "Waterloo Rd / HKBU", landmarkTC: "窩打老道 / 浸大", latitude: 22.3366, longitude: 114.1766, platformPosition: 0.22),
            MTRExitInfo(stationCode: "KOT", exitCode: "E", landmarkEN: "Public Transport Interchange", landmarkTC: "公共交通交匯處", latitude: 22.3362, longitude: 114.1757, platformPosition: 0.78)
        ],
        "DIH": [
            MTRExitInfo(stationCode: "DIH", exitCode: "C2", landmarkEN: "Plaza Hollywood / Bus Terminus", landmarkTC: "荷里活廣場 / 巴士總站", latitude: 22.3407, longitude: 114.2019, platformPosition: 0.50),
            MTRExitInfo(stationCode: "DIH", exitCode: "A1", landmarkEN: "Lung Cheung Rd / Tai Hom", landmarkTC: "龍翔道 / 大磡", latitude: 22.3396, longitude: 114.2013, platformPosition: 0.22)
        ],
        "CHH": [
            MTRExitInfo(stationCode: "CHH", exitCode: "C4", landmarkEN: "Choi Hung Bus Terminus / Clear Water Bay Rd", landmarkTC: "彩虹巴士總站 / 清水灣道", latitude: 22.3346, longitude: 114.2096, platformPosition: 0.50),
            MTRExitInfo(stationCode: "CHH", exitCode: "A2", landmarkEN: "Choi Hung Estate", landmarkTC: "彩虹邨", latitude: 22.3352, longitude: 114.2082, platformPosition: 0.25)
        ],
        "KOB": [
            MTRExitInfo(stationCode: "KOB", exitCode: "A", landmarkEN: "Telford Plaza", landmarkTC: "德福廣場", latitude: 22.3236, longitude: 114.2136, platformPosition: 0.45),
            MTRExitInfo(stationCode: "KOB", exitCode: "B", landmarkEN: "Kwun Tong Rd / East Kowloon", landmarkTC: "觀塘道 / 東九龍", latitude: 22.3231, longitude: 114.2148, platformPosition: 0.72)
        ],
        "KWT": [
            MTRExitInfo(stationCode: "KWT", exitCode: "A2", landmarkEN: "apm / Millennium City", landmarkTC: "apm / 創紀之城", latitude: 22.3125, longitude: 114.2254, platformPosition: 0.32),
            MTRExitInfo(stationCode: "KWT", exitCode: "B1", landmarkEN: "Hoi Yuen Rd / Industrial Area", landmarkTC: "開源道 / 觀塘商貿區", latitude: 22.3114, longitude: 114.2266, platformPosition: 0.68),
            MTRExitInfo(stationCode: "KWT", exitCode: "D4", landmarkEN: "Lei Yue Mun Rd / Tsui Ping", landmarkTC: "鯉魚門道 / 翠屏", latitude: 22.3119, longitude: 114.2279, platformPosition: 0.85)
        ],
        "YAT": [
            MTRExitInfo(stationCode: "YAT", exitCode: "A", landmarkEN: "Domain / Bus Terminus", landmarkTC: "大本型 / 巴士總站", latitude: 22.2974, longitude: 114.2377, platformPosition: 0.50)
        ],
        "TKO": [
            MTRExitInfo(stationCode: "TKO", exitCode: "C", landmarkEN: "PopCorn / Bus Terminus", landmarkTC: "PopCorn / 巴士總站", latitude: 22.3078, longitude: 114.2597, platformPosition: 0.50)
        ],
        "KAT": [
            MTRExitInfo(stationCode: "KAT", exitCode: "C", landmarkEN: "AIRSIDE / Kai Tak Station Square", landmarkTC: "AIRSIDE / 啟德車站廣場", latitude: 22.3310, longitude: 114.1984, platformPosition: 0.30),
            MTRExitInfo(stationCode: "KAT", exitCode: "D", landmarkEN: "Kai Tak Sports Park", landmarkTC: "啟德體育園", latitude: 22.3292, longitude: 114.1988, platformPosition: 0.72),
            MTRExitInfo(stationCode: "KAT", exitCode: "A", landmarkEN: "Kai Ching Estate / Muk On St", landmarkTC: "啟晴邨 / 沐安街", latitude: 22.3313, longitude: 114.2007, platformPosition: 0.18)
        ],
        "TAW": [
            MTRExitInfo(stationCode: "TAW", exitCode: "B", landmarkEN: "Bus Terminus / The Wai", landmarkTC: "大圍巴士總站 / 圍方", latitude: 22.3728, longitude: 114.1782, platformPosition: 0.52),
            MTRExitInfo(stationCode: "TAW", exitCode: "A", landmarkEN: "Tsuen Nam Rd", landmarkTC: "村南道", latitude: 22.3735, longitude: 114.1790, platformPosition: 0.28)
        ],
        "SHT": [
            MTRExitInfo(stationCode: "SHT", exitCode: "A3", landmarkEN: "New Town Plaza", landmarkTC: "新城市廣場", latitude: 22.3822, longitude: 114.1879, platformPosition: 0.50),
            MTRExitInfo(stationCode: "SHT", exitCode: "B", landmarkEN: "Pai Tau St / Bus Terminus", landmarkTC: "排頭街 / 巴士總站", latitude: 22.3829, longitude: 114.1870, platformPosition: 0.22)
        ],
        "TWW": [
            MTRExitInfo(stationCode: "TWW", exitCode: "C", landmarkEN: "OP Mall / Tsuen Wan Pier", landmarkTC: "海之戀商場 / 荃灣碼頭", latitude: 22.3682, longitude: 114.1098, platformPosition: 0.45),
            MTRExitInfo(stationCode: "TWW", exitCode: "A", landmarkEN: "Tai Ho Rd / Bus Terminus", landmarkTC: "大河道 / 巴士總站", latitude: 22.3689, longitude: 114.1103, platformPosition: 0.22)
        ],
        "YUL": [
            MTRExitInfo(stationCode: "YUL", exitCode: "G1", landmarkEN: "Light Rail Yuen Long Stop", landmarkTC: "輕鐵元朗站", latitude: 22.4452, longitude: 114.0352, platformPosition: 0.55),
            MTRExitInfo(stationCode: "YUL", exitCode: "K", landmarkEN: "YOHO Mall", landmarkTC: "形點商場", latitude: 22.4465, longitude: 114.0355, platformPosition: 0.28)
        ],
        "TUM": [
            MTRExitInfo(stationCode: "TUM", exitCode: "B", landmarkEN: "Light Rail Tuen Mun Stop", landmarkTC: "輕鐵屯門站", latitude: 22.3951, longitude: 113.9735, platformPosition: 0.45),
            MTRExitInfo(stationCode: "TUM", exitCode: "C3", landmarkEN: "V city / Bus Terminus", landmarkTC: "V city / 巴士總站", latitude: 22.3957, longitude: 113.9728, platformPosition: 0.72)
        ]
    ]

    /// Finds the closest documented MTR exit at `stationCode` to `targetCoordinate`.
    public static func nearestExit(at stationCode: String, to targetCoordinate: CLLocationCoordinate2D) -> MTRExitInfo? {
        guard let exits = exitsByStation[stationCode], !exits.isEmpty else { return nil }
        let targetLoc = CLLocation(latitude: targetCoordinate.latitude, longitude: targetCoordinate.longitude)
        var best: MTRExitInfo?
        var bestDist = Double.greatestFiniteMagnitude
        for exit in exits {
            let d = targetLoc.distance(from: CLLocation(latitude: exit.latitude, longitude: exit.longitude))
            if d < bestDist {
                bestDist = d
                var copy = exit
                copy.distanceMeters = d
                best = copy
            }
        }
        return best
    }

    /// Computes direction-aware best MTR train car/carriage (`最佳車廂`) and exit (`出口`) for an MTR trip leg.
    public static func recommend(
        lineCode: String,
        boardingStationCode: String,
        alightingStationCode: String,
        nextLeg: TripLeg? = nil,
        destinationCoordinate: CLLocationCoordinate2D? = nil
    ) -> MTRCarriageAdvice? {
        let totalCars = lineCarCounts[lineCode] ?? 8
        let isMovingUp = determineIsMovingUp(lineCode: lineCode, from: boardingStationCode, to: alightingStationCode)
        // East Rail Line 9-car R-Train: First Class is Car 4 southbound (DOWN, toward Admiralty)
        // and Car 6 northbound (UP, toward Lo Wu / Lok Ma Chau)!
        let firstClassCar: Int? = (lineCode == "EAL") ? (isMovingUp ? 6 : 4) : nil

        func avoidFirstClass(_ cars: [Int]) -> [Int] {
            guard let fc = firstClassCar else { return cars }
            let filtered = cars.filter { $0 != fc }
            if !filtered.isEmpty { return filtered }
            let adj = fc > 1 ? fc - 1 : fc + 1
            return [adj]
        }

        // 1. If next leg is another MTR line -> recommend fastest platform transfer car!
        if let next = nextLeg, next.busOperator == .mtr {
            let key = "\(alightingStationCode):\(lineCode)>\(next.routeCode)"
            let platformPos = interchangePositions[key] ?? 0.50
            let cars = avoidFirstClass(carsFor(platformPosition: platformPos, totalCars: totalCars, isMovingUp: isMovingUp))
            let zone = zoneLabel(cars: cars, totalCars: totalCars)
            let nextLineEN = MTRStationDirectory.lineNames[next.routeCode]?.en ?? next.routeCode
            let nextLineTC = MTRStationDirectory.lineNames[next.routeCode]?.tc ?? next.routeCode
            return MTRCarriageAdvice(
                totalCars: totalCars,
                recommendedCars: cars,
                zoneEN: zone.en,
                zoneTC: zone.tc,
                reasonEN: "Fastest transfer to \(nextLineEN)",
                reasonTC: "最快轉乘\(nextLineTC)",
                firstClassCar: firstClassCar,
                exitInfo: nil
            )
        }

        // 2. Otherwise find the nearest exit to either the next bus/tram/ferry stop OR the final destination.
        let targetCoord: CLLocationCoordinate2D? = nextLeg?.boardingStop.coordinate ?? destinationCoordinate
        guard let coord = targetCoord else { return nil }

        if let exit = nearestExit(at: alightingStationCode, to: coord) {
            let cars = avoidFirstClass(carsFor(platformPosition: exit.platformPosition, totalCars: totalCars, isMovingUp: isMovingUp))
            let zone = zoneLabel(cars: cars, totalCars: totalCars)
            let reasonEN: String
            let reasonTC: String
            if let next = nextLeg {
                reasonEN = "Exit \(exit.exitCode) for \(next.busOperator.displayName) \(next.routeCode)"
                reasonTC = "\(exit.exitCode) 出口轉乘\(next.busOperator.displayName) \(next.routeCode)"
            } else {
                reasonEN = "Exit \(exit.exitCode) (\(exit.landmarkEN))"
                reasonTC = "\(exit.exitCode) 出口（\(exit.landmarkTC)）"
            }
            return MTRCarriageAdvice(
                totalCars: totalCars,
                recommendedCars: cars,
                zoneEN: zone.en,
                zoneTC: zone.tc,
                reasonEN: reasonEN,
                reasonTC: reasonTC,
                firstClassCar: firstClassCar,
                exitInfo: exit
            )
        }

        // 3. Honest fallback if station exits are not yet mapped
        let midCar = max(1, (totalCars + 1) / 2)
        let rawCars = totalCars >= 6 ? [midCar, min(totalCars, midCar + 1)] : [midCar]
        let cars = avoidFirstClass(rawCars)
        let zone = zoneLabel(cars: cars, totalCars: totalCars)
        return MTRCarriageAdvice(
            totalCars: totalCars,
            recommendedCars: cars,
            zoneEN: zone.en,
            zoneTC: zone.tc,
            reasonEN: "Balanced platform position",
            reasonTC: "均衡月台位置",
            firstClassCar: firstClassCar,
            exitInfo: nil
        )
    }

    /// True if traveling toward the UP terminus (higher index in `lineStationOrder`).
    public static func determineIsMovingUp(lineCode: String, from: String, to: String) -> Bool {
        guard let order = lineStationOrder[lineCode],
              let fromIdx = order.firstIndex(of: from),
              let toIdx = order.firstIndex(of: to) else {
            return true
        }
        return toIdx > fromIdx
    }

    /// Converts a physical platform position (`0.0` = UP end, `1.0` = DOWN end) and travel direction
    /// into 1-indexed train car numbers counted from the **front** of the moving train (`1` = front car).
    public static func carsFor(platformPosition: Double, totalCars: Int, isMovingUp: Bool) -> [Int] {
        let clamped = max(0.0, min(1.0, platformPosition))
        let frontRelativePos = isMovingUp ? clamped : (1.0 - clamped)
        let centerCar = max(1, min(totalCars, Int(round(frontRelativePos * Double(totalCars - 1))) + 1))

        if totalCars <= 4 {
            return [centerCar]
        }
        let neighbor = centerCar < totalCars ? centerCar + 1 : centerCar - 1
        return [min(centerCar, neighbor), max(centerCar, neighbor)]
    }

    private static func zoneLabel(cars: [Int], totalCars: Int) -> (en: String, tc: String) {
        let avg = Double(cars.reduce(0, +)) / Double(max(1, cars.count))
        let ratio = avg / Double(max(1, totalCars))
        if ratio <= 0.36 {
            return ("Front", "車頭")
        } else if ratio >= 0.68 {
            return ("Rear", "車尾")
        } else {
            return ("Middle", "車廂中段")
        }
    }
}
