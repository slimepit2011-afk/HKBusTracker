import ActivityKit
import HKBusCore
import SwiftUI
import WidgetKit

@main
struct HKBusWidgetBundle: WidgetBundle {
    var body: some Widget {
        BusLiveActivityWidget()
        HKBusLiveETAsWidget()
        HKBusCommuteWidget()
    }
}

struct BusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BusLiveActivityAttributes.self) { context in
            let brandColor = Self.brandColor(operatorRaw: context.attributes.operatorRaw, route: context.attributes.route)
            let textColor: Color = (context.attributes.operatorRaw == BusOperator.citybus.rawValue) ? .black : .white

            // iPhone Lock Screen & StandBy Live Activity banner
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(context.attributes.operatorName)
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(brandColor, in: Capsule())
                                .foregroundStyle(textColor)

                            Text(context.attributes.route)
                                .font(.system(.headline, design: .rounded).bold())
                                .foregroundStyle(.white)

                            if let carHint = context.state.carriageHint {
                                Text(carHint)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.white.opacity(0.18), in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            if let exitHint = context.state.exitHint {
                                Text(exitHint)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(brandColor.opacity(0.35), in: Capsule())
                                    .foregroundStyle(.white)
                            }
                        }

                        if context.state.isNavigationMode, let alight = context.state.alightingStopName {
                            Text("Drop off → \(alight)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(1)
                        } else {
                            Text("\(context.attributes.stopName) → \(context.attributes.destination)")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        if context.state.isNavigationMode, let rem = context.state.stopsRemaining {
                            Text("\(rem)")
                                .font(.title2.monospacedDigit().bold())
                                .foregroundStyle(brandColor)
                            Text(rem == 1 ? "stop left" : "stops left")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.75))
                        } else {
                            Text(context.state.etaDate, style: .timer)
                                .font(.title2.monospacedDigit().bold())
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.trailing)
                            Text(context.state.etaDate.formatted(date: .omitted, time: .shortened))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }

                // Active Navigation progress bar OR Backup ETAs row
                if context.state.isNavigationMode,
                   let rem = context.state.stopsRemaining,
                   let total = context.state.totalStops, total > 0 {
                    let completed = max(0, total - rem)
                    let progress = min(1.0, max(0.05, Double(completed) / Double(total)))
                    ProgressView(value: progress)
                        .tint(brandColor)
                } else if !context.state.secondaryETADates.isEmpty {
                    HStack(spacing: 6) {
                        Text("Next:")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.65))
                        ForEach(Array(context.state.secondaryETADates.prefix(2).enumerated()), id: \.offset) { idx, dt in
                            if idx > 0 {
                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                            let mins = max(0, Int(floor(dt.timeIntervalSinceNow / 60.0)))
                            Text("\(mins)m (\(dt.formatted(date: .omitted, time: .shortened)))")
                                .font(.caption2.monospacedDigit().weight(.medium))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        Spacer()
                        Text("Refreshed \(context.state.lastRefreshedAt.formatted(date: .omitted, time: .shortened))")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
            }
            .padding()
            .activityBackgroundTint(.black.opacity(0.88))
            .activitySystemActionForegroundColor(.white)
            .accessibilityElement(children: .combine)
            .accessibilityLabel({
                if context.state.isNavigationMode, let rem = context.state.stopsRemaining {
                    return "\(context.attributes.operatorName) \(context.attributes.route), \(rem) stops left to \(context.state.alightingStopName ?? context.attributes.destination)"
                }
                return "\(context.attributes.operatorName) \(context.attributes.route) from \(context.attributes.stopName) to \(context.attributes.destination), arriving at \(context.state.etaDate.formatted(date: .omitted, time: .shortened))"
            }())
        } dynamicIsland: { context in
            let brandColor = Self.brandColor(operatorRaw: context.attributes.operatorRaw, route: context.attributes.route)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(brandColor)
                            .frame(width: 9, height: 9)
                        Text(context.attributes.route)
                            .font(.system(.headline, design: .rounded).bold())
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isNavigationMode, let rem = context.state.stopsRemaining {
                        Text("\(rem) stp")
                            .font(.headline.monospacedDigit().bold())
                            .foregroundStyle(brandColor)
                    } else {
                        Text(context.state.etaDate, style: .timer)
                            .font(.headline.monospacedDigit().bold())
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        if context.state.isNavigationMode,
                           let rem = context.state.stopsRemaining,
                           let total = context.state.totalStops, total > 0 {
                            let progress = min(1.0, max(0.05, Double(max(0, total - rem)) / Double(total)))
                            HStack {
                                Text("→ \(context.state.alightingStopName ?? context.attributes.destination)")
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                Spacer()
                                if let hint = context.state.exitHint ?? context.state.carriageHint {
                                    Text(hint)
                                        .font(.caption2.bold())
                                        .foregroundStyle(brandColor)
                                }
                            }
                            ProgressView(value: progress)
                                .tint(brandColor)
                        } else {
                            HStack {
                                Text("\(context.attributes.stopName) → \(context.attributes.destination)")
                                    .font(.caption)
                                    .lineLimit(1)
                                Spacer()
                                if let next = context.state.secondaryETADates.first {
                                    let mins = max(0, Int(floor(next.timeIntervalSinceNow / 60.0)))
                                    Text("+\(mins)m")
                                        .font(.caption2.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    Circle().fill(brandColor).frame(width: 6, height: 6)
                    Text(context.attributes.route)
                        .font(.caption.bold())
                }
            } compactTrailing: {
                if context.state.isNavigationMode, let rem = context.state.stopsRemaining {
                    Text("\(rem)s")
                        .font(.caption.monospacedDigit().bold())
                        .foregroundStyle(brandColor)
                } else {
                    Text(context.state.etaDate, style: .timer)
                        .font(.caption.monospacedDigit().bold())
                        .frame(maxWidth: 48)
                }
            } minimal: {
                Circle()
                    .fill(brandColor)
                    .frame(width: 12, height: 12)
                    .overlay(
                        Image(systemName: "bus.fill")
                            .font(.system(size: 7))
                            .foregroundStyle(.white)
                    )
            }
        }
    }

    static func brandColor(operatorRaw: String, route: String) -> Color {
        guard let op = BusOperator(rawValue: operatorRaw) else { return .blue }
        if op == .mtr {
            return MTRStationDirectory.lineColor(route)
        }
        return op.pinColor
    }
}
