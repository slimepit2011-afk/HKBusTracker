import CoreLocation
import HKBusCore
import SwiftUI

/// V2 Route inspector displaying Octopus full fare, First/Last bus schedule, direction flip,
/// highlighted Closest Stop to You card, and a visual connected timeline of every stop with live ETAs.
struct RouteDetailSheetView: View {
    let route: BusRoute
    @ObservedObject var viewModel: BusMapViewModel
    @ObservedObject var locationManager: LocationManager
    @ObservedObject private var languageSettings = LanguageSettings.shared
    var onSelectStop: (BusStop) -> Void
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerView
            Divider()
            stopsTimelineView
        }
        .background(.background)
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 10) {
                OperatorBadgePill(busOperator: route.busOperator)

                Text(route.routeCode)
                    .font(.system(.title2, design: .rounded, weight: .bold))

                if let fare = route.formattedFare {
                    Text(fare)
                        .font(.caption.monospacedDigit().bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(route.busOperator.pinColor.opacity(0.14), in: Capsule())
                        .foregroundStyle(.primary)
                }

                Spacer()

                if viewModel.isLoadingRouteETAs && !viewModel.selectedRouteStops.isEmpty {
                    ProgressView()
                        .controlSize(.small)
                }

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LocalizationHelper.text(en: "Close route details", tc: "關閉路線詳情"))
            }

            Text("\(route.localizedOrigin) → \(route.localizedDestination)")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 8) {
                if let hours = route.formattedServiceHours {
                    Label(hours, systemImage: "clock.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(Color.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Text(
                        LocalizationHelper.text(
                            en: "Live stop sequence & arrivals",
                            tc: "實時途經車站及到站時間"
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                if viewModel.oppositeRoute(for: route) != nil {
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            viewModel.flipSelectedRouteDirection()
                        }
                    } label: {
                        Label(
                            LocalizationHelper.text(en: "Reverse", tc: "對調方向"),
                            systemImage: "arrow.left.arrow.right"
                        )
                        .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityLabel(LocalizationHelper.text(en: "Reverse route direction", tc: "對調路線方向"))
                }
            }
        }
        .padding(14)
    }

    @ViewBuilder
    private var stopsTimelineView: some View {
        if viewModel.isLoadingRouteStops {
            ProgressView(LocalizationHelper.text(en: "Loading route stops…", tc: "正在載入路線車站…"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.selectedRouteStops.isEmpty {
            ContentUnavailableView(
                LocalizationHelper.text(en: "No Stops Found", tc: "找不到路線車站"),
                systemImage: "bus"
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let closest = viewModel.closestRouteStop(to: locationManager.userLocation)
            TimelineView(.periodic(from: .now, by: 15)) { context in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if let closest {
                            Label(
                                LocalizationHelper.text(en: "CLOSEST STOP TO YOU", tc: "距離你最近的車站"),
                                systemImage: "location.fill"
                            )
                            .font(.caption2.bold())
                            .foregroundStyle(.tint)
                            .padding(.top, 2)

                            closestStopCard(
                                stop: closest.stop,
                                distance: closest.distance,
                                index: closest.index,
                                eta: viewModel.routeStopETAs[closest.stop.id],
                                referenceDate: context.date
                            )
                        }

                        Text(
                            LocalizationHelper.text(
                                en: "ALL STOPS (\(viewModel.selectedRouteStops.count))",
                                tc: "全部途經車站 (\(viewModel.selectedRouteStops.count))"
                            )
                        )
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)

                        ForEach(Array(viewModel.selectedRouteStops.enumerated()), id: \.offset) { index, stop in
                            let dist = locationManager.userLocation?.distance(from: stop.location)
                            let isClosest = closest?.stop.id == stop.id
                            stopTimelineCard(
                                index: index,
                                totalCount: viewModel.selectedRouteStops.count,
                                stop: stop,
                                distance: dist,
                                isClosest: isClosest,
                                eta: viewModel.routeStopETAs[stop.id],
                                referenceDate: context.date
                            )
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func closestStopCard(
        stop: BusStop,
        distance: CLLocationDistance,
        index: Int,
        eta: BusETA?,
        referenceDate: Date
    ) -> some View {
        Button {
            onSelectStop(stop)
        } label: {
            HStack(spacing: 12) {
                Text("\(index + 1)")
                    .font(.caption.monospacedDigit().bold())
                    .frame(width: 30, height: 30)
                    .background(route.busOperator.pinColor, in: Circle())
                    .foregroundStyle(route.busOperator.badgeTextColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(stop.localizedName)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(LocalizationHelper.formatDistance(distance))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .layoutPriority(1)

                Spacer()

                etaBadge(eta: eta, referenceDate: referenceDate)
            }
            .padding(11)
            .transitCard(highlighted: true, accent: route.busOperator.pinColor)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            LocalizationHelper.text(
                en: "Closest stop \(index + 1): \(stop.localizedName), \(LocalizationHelper.formatDistance(distance)), \(eta?.formattedCountdown(from: referenceDate) ?? "no ETA")",
                tc: "最近第 \(index + 1) 站：\(stop.localizedName)，\(LocalizationHelper.formatDistance(distance))，\(eta?.formattedCountdown(from: referenceDate) ?? "暫無班次")"
            )
        )
    }

    private func stopTimelineCard(
        index: Int,
        totalCount: Int,
        stop: BusStop,
        distance: CLLocationDistance?,
        isClosest: Bool,
        eta: BusETA?,
        referenceDate: Date
    ) -> some View {
        Button {
            onSelectStop(stop)
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    Circle()
                        .fill(isClosest ? route.busOperator.pinColor : route.busOperator.pinColor.opacity(0.16))
                        .frame(width: 26, height: 26)
                    Text("\(index + 1)")
                        .font(.caption2.monospacedDigit().bold())
                        .foregroundStyle(isClosest ? route.busOperator.badgeTextColor : .primary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(stop.localizedName)
                            .font(.subheadline.weight(isClosest ? .bold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        if isClosest {
                            Text(LocalizationHelper.text(en: "Closest", tc: "最近"))
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(.blue.opacity(0.16), in: Capsule())
                                .foregroundStyle(.blue)
                                .fixedSize()
                        }
                    }

                    HStack(spacing: 6) {
                        if let distance {
                            Text(LocalizationHelper.formatDistance(distance))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        if !stop.alternateName.isEmpty && stop.alternateName != stop.localizedName {
                            Text(stop.alternateName)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .layoutPriority(1)

                Spacer()

                etaBadge(eta: eta, referenceDate: referenceDate)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .transitCard(highlighted: isClosest, accent: .blue)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel({
            let distStr = distance.map { ", \(LocalizationHelper.formatDistance($0))" } ?? ""
            let etaStr = eta.map { ", \($0.formattedCountdown(from: referenceDate))" } ?? ""
            return LocalizationHelper.text(
                en: "Stop \(index + 1): \(stop.localizedName)\(distStr)\(etaStr)",
                tc: "第 \(index + 1) 站：\(stop.localizedName)\(distStr)\(etaStr)"
            )
        }())
    }

    @ViewBuilder
    private func etaBadge(eta: BusETA?, referenceDate: Date) -> some View {
        Group {
            if let eta {
                VStack(alignment: .trailing, spacing: 1) {
                    let mins = eta.minutesRemaining(from: referenceDate)
                    HStack(spacing: 4) {
                        if let mins, mins <= 2 {
                            ImminentArrivalDot()
                        }
                        Text(eta.formattedCountdown(from: referenceDate))
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle((mins ?? 99) <= 1 ? .green : .primary)
                    }

                    if let etaDate = eta.etaDate {
                        Text(etaDate.formatted(date: .omitted, time: .shortened))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            } else if viewModel.isLoadingRouteETAs {
                ProgressView()
                    .controlSize(.mini)
            } else {
                Text("—")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}
