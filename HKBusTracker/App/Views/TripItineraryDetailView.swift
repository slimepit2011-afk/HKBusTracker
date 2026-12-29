import CoreLocation
import HKBusCore
import SwiftUI

/// Full V2 overview of a proposed multi-leg trip before (or while) selecting it for live navigation.
/// Displays total time, estimated Octopus fare, expandable intermediate stops, and alighting alert preference (`Off | 1 | 2 | 3 stops`).
struct TripItineraryDetailView: View {
    let itinerary: TripItinerary
    var locationManager: LocationManager? = nil
    var isAlreadyNavigating: Bool
    var onSelectStop: (BusStop) -> Void
    var onSelectAndNavigate: (Int) -> Void
    var onBack: () -> Void

    @State private var expandedLegIDs: Set<String> = []
    @State private var alertStopsBeforeAlighting: Int = 1
    @ObservedObject private var languageSettings = LanguageSettings.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    onBack()
                } label: {
                    Label(
                        LocalizationHelper.text(en: "All Routes", tc: "返回路線列表"),
                        systemImage: "chevron.left"
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LocalizationHelper.text(en: "Back to all routes", tc: "返回路線列表"))

                Spacer()

                Text(LocalizationHelper.text(en: "Route Overview", tc: "路線詳情總覽"))
                    .font(.subheadline.bold())

                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    summaryCard

                    walkStepRow(
                        icon: "figure.walk",
                        title: LocalizationHelper.text(
                            en: "Walk to \(itinerary.legs.first?.boardingStop.localizedName ?? itinerary.destinationName)",
                            tc: "步行往 \(itinerary.legs.first?.boardingStop.localizedName ?? itinerary.destinationName)"
                        ),
                        detail: "\(LocalizationHelper.formatDistance(itinerary.initialWalkMeters)) • \(itinerary.initialWalkMinutes) min"
                    )

                    ForEach(Array(itinerary.legs.enumerated()), id: \.element.id) { idx, leg in
                        legCard(leg: leg, index: idx)

                        if idx < itinerary.transferWalkMeters.count {
                            let walkM = itinerary.transferWalkMeters[idx]
                            let nextStop = itinerary.legs[idx + 1].boardingStop.localizedName
                            walkStepRow(
                                icon: "arrow.triangle.swap",
                                title: LocalizationHelper.text(
                                    en: "Transfer walk to \(nextStop)",
                                    tc: "轉乘步行往 \(nextStop)"
                                ),
                                detail: LocalizationHelper.formatDistance(walkM)
                            )
                        }
                    }

                    if !itinerary.legs.isEmpty {
                        walkStepRow(
                            icon: "flag.checkered",
                            title: LocalizationHelper.text(
                                en: "Walk to \(itinerary.destinationName)",
                                tc: "步行前往 \(itinerary.destinationName)"
                            ),
                            detail: "\(LocalizationHelper.formatDistance(itinerary.finalWalkMeters)) • \(itinerary.finalWalkMinutes) min"
                        )
                    }
                }
                .padding(14)
            }

            Divider()

            // Background location rationale banner on iOS when user only granted When-In-Use
            #if os(iOS)
            if let locationManager, locationManager.needsAlwaysUpgradeForBackgroundNav && !itinerary.legs.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "location.circle.fill")
                        .foregroundStyle(.blue)
                    Text(
                        LocalizationHelper.text(
                            en: "Allow \"Always\" location so voice guidance & alighting alerts work when locked.",
                            tc: "允許「永遠」定位，讓鎖定畫面期間語音導航及落車提示持續運作。"
                        )
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button(LocalizationHelper.text(en: "Enable", tc: "啟用")) {
                        locationManager.requestAlwaysAuthorizationForNavigation()
                    }
                    .font(.caption2.bold())
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
            }
            #endif

            // Alighting alert selector (Off | 1 stop [default] | 2 stops | 3 stops)
            if !itinerary.legs.isEmpty {
                HStack(spacing: 8) {
                    Label(
                        LocalizationHelper.text(en: "Alight Alert:", tc: "落車提示："),
                        systemImage: "bell.badge.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                    Picker("", selection: $alertStopsBeforeAlighting) {
                        Text(LocalizationHelper.text(en: "Off", tc: "不提示")).tag(0)
                        Text(LocalizationHelper.text(en: "1 stop", tc: "前1站")).tag(1)
                        Text(LocalizationHelper.text(en: "2 stops", tc: "前2站")).tag(2)
                        Text(LocalizationHelper.text(en: "3 stops", tc: "前3站")).tag(3)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel(LocalizationHelper.text(en: "Alighting alert before drop off", tc: "落車提示站數"))
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
            }

            HStack(spacing: 10) {
                Button {
                    onBack()
                } label: {
                    Text(LocalizationHelper.text(en: "Switch Route", tc: "切換其他路線"))
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(LocalizationHelper.text(en: "Switch route", tc: "切換其他路線"))

                Button {
                    onSelectAndNavigate(alertStopsBeforeAlighting)
                } label: {
                    Label(
                        isAlreadyNavigating
                            ? LocalizationHelper.text(en: "Switch & Go", tc: "切換並導航")
                            : LocalizationHelper.text(en: "Select & Go", tc: "選擇並導航"),
                        systemImage: "location.north.fill"
                    )
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(
                    isAlreadyNavigating
                        ? LocalizationHelper.text(en: "Switch route and start navigation", tc: "切換路線並開始導航")
                        : LocalizationHelper.text(en: "Select route and start navigation", tc: "選擇此路線並開始導航")
                )
            }
            .padding(14)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let reason = itinerary.recommendationReason {
                Text(reason)
                    .font(.caption.bold())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                    .foregroundStyle(.tint)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(
                    LocalizationHelper.text(
                        en: "\(itinerary.totalMinutes) min",
                        tc: "\(itinerary.totalMinutes) 分鐘"
                    )
                )
                .font(.title2.monospacedDigit().bold())

                if let fare = itinerary.formattedTotalFare {
                    Text(fare)
                        .font(.subheadline.monospacedDigit().bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(.tint)
                }

                let arrival = Date().addingTimeInterval(TimeInterval(itinerary.totalMinutes * 60))
                Text(
                    LocalizationHelper.text(
                        en: "• Arrive \(arrival.formatted(date: .omitted, time: .shortened))",
                        tc: "• 預計 \(arrival.formatted(date: .omitted, time: .shortened)) 到達"
                    )
                )
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)

                Spacer()
            }

            Text(
                LocalizationHelper.text(
                    en: "\(itinerary.transferCount) transfer(s) • Total walk \(LocalizationHelper.formatDistance(itinerary.totalWalkMeters))",
                    tc: "轉乘 \(itinerary.transferCount) 次 • 總步行 \(LocalizationHelper.formatDistance(itinerary.totalWalkMeters))"
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            if !itinerary.legs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(Array(itinerary.legs.enumerated()), id: \.element.id) { idx, leg in
                            if idx > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            let bg = leg.busOperator == .mtr
                                ? MTRStationDirectory.lineColor(leg.routeCode)
                                : leg.busOperator.pinColor
                            HStack(spacing: 4) {
                                Image(systemName: leg.busOperator.symbolName)
                                    .font(.system(size: 9, weight: .bold))
                                Text("\(leg.busOperator.displayName) \(leg.routeCode)")
                                    .font(.caption.bold())
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(bg, in: Capsule())
                            .foregroundStyle(leg.busOperator.badgeTextColor)
                        }
                    }
                }
            }

            if let warn = itinerary.warningNote {
                Label(warn, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.orange)
            }

            if !itinerary.trafficAlerts.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(itinerary.trafficAlerts.prefix(2)) { alert in
                        Text("TD: \(alert.localizedDetail) • \(alert.localizedLocation)")
                            .font(.caption2)
                            .foregroundStyle(alert.severity.color)
                    }
                }
            }

            if !itinerary.verificationBadges.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(itinerary.verificationBadges, id: \.self) { badge in
                            Label(badge, systemImage: "checkmark.seal.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.green)
                        }
                    }
                }
            }
        }
        .padding(12)
        .transitCard(highlighted: true)
    }

    private func walkStepRow(icon: String, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(.cyan)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }

    private func legCard(leg: TripLeg, index: Int) -> some View {
        let isExpanded = expandedLegIDs.contains(leg.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                RouteCodePlate(busOperator: leg.busOperator, routeCode: leg.routeCode, large: true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("\(leg.busOperator.displayName) • \(leg.displayRouteName)")
                            .font(.subheadline.bold())
                        if let fare = leg.formattedFare {
                            FareBadgePill(text: fare)
                        }
                    }
                    if let hours = leg.serviceHours {
                        Text(hours)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if let wait = leg.liveWaitMinutes {
                    Text(
                        LocalizationHelper.text(
                            en: "In \(wait)m",
                            tc: "\(wait)分鐘"
                        )
                    )
                    .font(.caption.monospacedDigit().bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(.green.opacity(0.16), in: Capsule())
                    .foregroundStyle(.green)
                }
            }

            HStack(spacing: 6) {
                Text(LocalizationHelper.text(en: "Board:", tc: "上車："))
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                Button {
                    onSelectStop(leg.boardingStop)
                } label: {
                    Text(leg.boardingStop.localizedName)
                        .font(.caption.weight(.medium))
                        .underline()
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                Text(LocalizationHelper.text(en: "Drop off:", tc: "落車："))
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                Button {
                    onSelectStop(leg.alightingStop)
                } label: {
                    Text(leg.alightingStop.localizedName)
                        .font(.caption.weight(.medium))
                        .underline()
                }
                .buttonStyle(.plain)
            }

            if let advice = leg.mtrCarriageAdvice, leg.busOperator == .mtr {
                MTRCarriageAdviceCard(advice: advice, lineCode: leg.routeCode)
            }

            if !leg.alternativeRoutes.isEmpty {
                Text(
                    LocalizationHelper.text(
                        en: "Alternative transfers: \(leg.alternativeRoutes.joined(separator: ", "))",
                        tc: "其他可轉乘路線：\(leg.alternativeRoutes.joined(separator: "、"))"
                    )
                )
                .font(.caption2.weight(.medium))
                .foregroundStyle(.tint)
            }

            if leg.stopCoordinates.count > 2 {
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        if isExpanded {
                            expandedLegIDs.remove(leg.id)
                        } else {
                            expandedLegIDs.insert(leg.id)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(
                            LocalizationHelper.text(
                                en: "\(leg.stopCount) stops (~\(leg.estimatedRideMinutes) min)",
                                tc: "途經 \(leg.stopCount) 站 (約 \(leg.estimatedRideMinutes) 分鐘)"
                            )
                        )
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                if isExpanded {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(leg.stopCoordinates.enumerated()), id: \.offset) { sIdx, stop in
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(sIdx == 0 || sIdx == leg.stopCoordinates.count - 1 ? leg.busOperator.pinColor : Color.secondary.opacity(0.4))
                                    .frame(width: 6, height: 6)
                                Text(stop.localizedName)
                                    .font(.caption2)
                                    .foregroundStyle(sIdx == 0 || sIdx == leg.stopCoordinates.count - 1 ? .primary : .secondary)
                            }
                        }
                    }
                    .padding(.leading, 4)
                }
            }
        }
        .padding(12)
        .transitCard()
    }
}
