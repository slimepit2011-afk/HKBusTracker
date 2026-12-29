import CoreLocation
import HKBusCore
import SwiftUI

/// Map surface styles selectable from the floating MapKit control bar.
enum TransitMapStyleOption: String, CaseIterable, Identifiable {
    case standard
    case hybrid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: return LocalizationHelper.text(en: "Map", tc: "地圖")
        case .hybrid:   return LocalizationHelper.text(en: "Satellite", tc: "衛星")
        }
    }

    var icon: String {
        switch self {
        case .standard: return "map.fill"
        case .hybrid:   return "globe.asia.australia.fill"
        }
    }
}

/// Unified V2 visual design tokens and reusable transit UI components across macOS and iOS.
enum TransitTheme {
    static let cardCornerRadius: CGFloat = 14
    static let compactCornerRadius: CGFloat = 10
}

struct TransitCardModifier: ViewModifier {
    var highlighted: Bool = false
    var accentColor: Color = .accentColor

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: TransitTheme.cardCornerRadius, style: .continuous)
                    .fill(highlighted ? accentColor.opacity(0.11) : Color.secondary.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: TransitTheme.cardCornerRadius, style: .continuous)
                    .strokeBorder(
                        highlighted ? accentColor.opacity(0.42) : Color.primary.opacity(0.08),
                        lineWidth: highlighted ? 1.25 : 0.85
                    )
            )
    }
}

extension View {
    func transitCard(highlighted: Bool = false, accent: Color = .accentColor) -> some View {
        modifier(TransitCardModifier(highlighted: highlighted, accentColor: accent))
    }
}

/// Compact pill showing a Hong Kong transit operator's vehicle icon and localized name.
struct OperatorBadgePill: View {
    let busOperator: BusOperator
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: busOperator.symbolName)
                .font(.system(size: compact ? 9 : 10, weight: .semibold))
            Text(busOperator.displayName)
                .font(compact ? .caption2.bold() : .caption.bold())
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 2.5 : 4)
        .background(busOperator.pinColor, in: Capsule())
        .foregroundStyle(busOperator.badgeTextColor)
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// Bold rounded route code plate colored by operator (or official MTR line color).
struct RouteCodePlate: View {
    let busOperator: BusOperator
    let routeCode: String
    var large: Bool = false

    private var badgeColor: Color {
        busOperator == .mtr ? MTRStationDirectory.lineColor(routeCode) : busOperator.pinColor
    }

    private var textColor: Color {
        busOperator == .citybus ? .black : .white
    }

    var body: some View {
        Text(routeCode)
            .font(.system(large ? .headline : .subheadline, design: .rounded, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(minWidth: large ? 52 : 46)
            .padding(.vertical, large ? 5.5 : 4)
            .padding(.horizontal, large ? 8 : 6.5)
            .background(
                LinearGradient(
                    colors: [badgeColor, badgeColor.opacity(0.86)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: large ? 9 : 7, style: .continuous)
            )
            .foregroundStyle(textColor)
            .shadow(color: badgeColor.opacity(0.22), radius: 3, y: 1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// Subtle Octopus fare pill (e.g. `$6.7`).
struct FareBadgePill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.monospacedDigit().weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.08), in: Capsule())
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// Gentle live green pulse dot for imminent (`<= 2 min`) departures, honoring Reduce Motion.
struct ImminentArrivalDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(.green)
            .frame(width: 7, height: 7)
            .scaleEffect(pulse && !reduceMotion ? 1.28 : 0.92)
            .opacity(pulse && !reduceMotion ? 0.65 : 1.0)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
    }
}

/// Official HKO warning icon badge rendered on a high-contrast white tile so dark-ink HKO symbols
/// (like Strong Monsoon Signal or Black Rainstorm) stay crisp in both Light and Dark Mode.
struct HKOWarningIconTile: View {
    let warning: HKOWarningSignal
    var size: CGFloat = 18

    var body: some View {
        Group {
            if let img = warning.swiftUIImage {
                img
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .padding(2)
                    .background(Color.white.opacity(0.96), in: RoundedRectangle(cornerRadius: max(4, size * 0.22), style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: max(4, size * 0.22), style: .continuous)
                            .strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5)
                    )
            } else {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: size * 0.7))
                    .foregroundStyle(.orange)
            }
        }
        .help(warning.localizedName)
    }
}

/// Live Hong Kong Observatory 1 d.p. temperature + official HKO warning icons.
/// Supports both a spacious full-width banner (for the macOS sidebar) and a compact pill (for iOS floating overlay).
struct HKWeatherPillView: View {
    @ObservedObject var weatherService: WeatherService = .shared
    var userLocation: CLLocation? = nil
    var fullWidthBanner: Bool = false
    @State private var showDetails: Bool = false

    var body: some View {
        if let snap = weatherService.snapshot {
            Button {
                showDetails.toggle()
            } label: {
                if fullWidthBanner {
                    HStack(spacing: 8) {
                        Image(systemName: snap.symbolName)
                            .foregroundStyle(snap.symbolColor)
                            .font(.subheadline.weight(.semibold))

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                Text(snap.formattedTemperature)
                                    .font(.subheadline.monospacedDigit().bold())
                                    .foregroundStyle(.primary)
                                    .fixedSize()

                                if let hum = snap.humidityPercent {
                                    Text("\(hum)%")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .fixedSize()
                                }
                            }

                            if let local = snap.nearestStationReading(to: userLocation),
                               local.stationEN != "HK Observatory" {
                                Text("\(local.localizedStationName) \(local.formattedTemperature)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            } else {
                                Text(LocalizationHelper.text(en: "HKO Live", tc: "香港天文台"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 4)

                        if !snap.activeWarnings.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(snap.activeWarnings.prefix(4)) { warning in
                                    HKOWarningIconTile(warning: warning, size: 26)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .transitCard()
                    .contentShape(Rectangle())
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: snap.symbolName)
                            .foregroundStyle(snap.symbolColor)
                            .font(.caption.weight(.semibold))

                        Text(snap.formattedTemperature)
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(.primary)
                            .fixedSize()

                        if !snap.activeWarnings.isEmpty {
                            HStack(spacing: 3) {
                                ForEach(snap.activeWarnings.prefix(4)) { warning in
                                    HKOWarningIconTile(warning: warning, size: 20)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
                }
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showDetails) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: snap.symbolName)
                            .font(.title2)
                            .foregroundStyle(snap.symbolColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(LocalizationHelper.text(en: "Hong Kong Observatory (Live 1-min)", tc: "香港天文台實時天氣 (每分鐘更新)"))
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Text(snap.compactSummary)
                                .font(.title3.monospacedDigit().bold())
                        }
                        Spacer()
                    }

                    if let local = snap.nearestStationReading(to: userLocation),
                       local.stationEN != "HK Observatory" {
                        HStack {
                            Label(
                                LocalizationHelper.text(
                                    en: "Nearest (\(local.localizedStationName))",
                                    tc: "最近氣象站（\(local.localizedStationName)）"
                                ),
                                systemImage: "location.fill"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            Spacer()
                            Text(local.formattedTemperature)
                                .font(.caption.monospacedDigit().bold())
                                .foregroundStyle(.tint)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    if !snap.activeWarnings.isEmpty {
                        Divider()
                        Text(LocalizationHelper.text(en: "ACTIVE HKO WARNING SIGNALS", tc: "現正生效天文台警告信號"))
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(snap.activeWarnings) { warning in
                                HStack(spacing: 10) {
                                    HKOWarningIconTile(warning: warning, size: 32)
                                    Text(warning.localizedName)
                                        .font(.caption.weight(.semibold))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    if snap.shouldRecommendShelteredRouting {
                        Divider()
                        Label(
                            LocalizationHelper.text(
                                en: "Rain-Smart / Comfort routing recommended in Trip Planner.",
                                tc: "建議於路線規劃開啟「避雨遮蔭優先」模式。"
                            ),
                            systemImage: "umbrella.fill"
                        )
                        .font(.caption2)
                        .foregroundStyle(.cyan)
                    }
                }
                .padding(14)
                .frame(minWidth: 295, maxWidth: 350)
            }
        }
    }
}

/// Split crimson/amber route plate for joint-operated KMB & Citybus routes (`聯營線`).
struct JointRouteCodePlate: View {
    let routeCode: String
    var large: Bool = false

    var body: some View {
        Text(routeCode)
            .font(.system(large ? .headline : .subheadline, design: .rounded, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(minWidth: large ? 52 : 46)
            .padding(.vertical, large ? 5.5 : 4)
            .padding(.horizontal, large ? 8 : 6.5)
            .background(
                LinearGradient(
                    colors: [BusOperator.kmb.pinColor, BusOperator.kmb.pinColor, BusOperator.citybus.pinColor, BusOperator.citybus.pinColor],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// Visual horizontal MTR train car diagram highlighting the best carriage (`最佳車廂 / 第X卡`)
/// and nearest exit (`出口`) for fastest transfer or shortest walk.
struct MTRCarriageAdviceCard: View {
    let advice: MTRCarriageAdvice
    let lineCode: String
    var compact: Bool = false

    private var lineColor: Color {
        MTRStationDirectory.lineColor(lineCode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(spacing: 6) {
                Image(systemName: "train.side.front.car")
                    .font(compact ? .caption2.bold() : .caption.bold())
                    .foregroundStyle(lineColor)

                Text(
                    LocalizationHelper.text(
                        en: "Best Car: \(advice.shortCarLabel) (\(advice.zoneEN))",
                        tc: "最佳車廂：\(advice.shortCarLabel)（\(advice.zoneTC)）"
                    )
                )
                .font(compact ? .caption2.bold() : .caption.bold())
                .foregroundStyle(.primary)

                Spacer(minLength: 4)

                if let exit = advice.exitInfo {
                    Text(exit.shortTitle)
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(lineColor.opacity(0.16), in: Capsule())
                        .foregroundStyle(lineColor)
                }
            }

            // Direction-aware mini train diagram (Car 1 = front in travel direction)
            HStack(spacing: 3) {
                Text(LocalizationHelper.text(en: "FRONT", tc: "車頭"))
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.trailing, 2)

                ForEach(1...advice.totalCars, id: \.self) { carNum in
                    let isRecommended = advice.recommendedCars.contains(carNum)
                    let isFirstClass = (advice.firstClassCar == carNum)
                    VStack(spacing: 1) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(isRecommended ? lineColor : Color.secondary.opacity(0.18))
                                .frame(height: compact ? 15 : 18)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(
                                            isFirstClass ? Color.yellow : (isRecommended ? Color.white.opacity(0.4) : Color.clear),
                                            lineWidth: isFirstClass ? 1.2 : 0.6
                                        )
                                )
                            Text("\(carNum)")
                                .font(.system(size: compact ? 8.5 : 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(isRecommended ? .white : .secondary)
                        }
                        if isFirstClass && !compact {
                            Text(LocalizationHelper.text(en: "1st", tc: "頭等"))
                                .font(.system(size: 7, weight: .semibold))
                                .foregroundStyle(.orange)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            if !compact {
                Text(advice.localizedReason)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(compact ? 7 : 9)
        .background(lineColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(lineColor.opacity(0.28), lineWidth: 0.9)
        )
    }
}

/// Compact tappable pill displaying live Transport Department Special Traffic News alerts.
struct TrafficAlertPillView: View {
    @ObservedObject private var alertService = TrafficAlertService.shared
    @State private var showSheet = false

    var body: some View {
        if !alertService.alerts.isEmpty {
            let hasHigh = alertService.alerts.contains { $0.severity == .high }
            Button {
                showSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2.bold())
                    Text("\(alertService.alerts.count)")
                        .font(.caption2.monospacedDigit().bold())
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background((hasHigh ? Color.red : Color.orange).opacity(0.92), in: Capsule())
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showSheet) {
                NavigationStack {
                    List(alertService.alerts) { alert in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Text(alert.severity.label)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(alert.severity.color.opacity(0.16), in: Capsule())
                                    .foregroundStyle(alert.severity.color)
                                Text(alert.localizedDetail.isEmpty ? alert.localizedHeading : alert.localizedDetail)
                                    .font(.caption.bold())
                                Spacer()
                                if let dt = alert.announcementDate {
                                    Text(dt.formatted(date: .omitted, time: .shortened))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if !alert.localizedLocation.isEmpty {
                                Text(alert.localizedLocation)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            Text(alert.localizedContent)
                                .font(.caption2)
                                .foregroundStyle(.primary)
                            if !alert.affectedMTRLines.isEmpty || !alert.affectedRoutes.isEmpty {
                                Text(
                                    (alert.affectedMTRLines + alert.affectedRoutes).joined(separator: " • ")
                                )
                                .font(.caption2.bold())
                                .foregroundStyle(alert.severity.color)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .navigationTitle(LocalizationHelper.text(en: "Traffic News", tc: "特別交通消息"))
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                }
                .frame(minWidth: 320, idealWidth: 360, minHeight: 280, idealHeight: 420)
            }
        }
    }
}
