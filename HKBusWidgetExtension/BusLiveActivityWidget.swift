import ActivityKit
import HKBusCore
import SwiftUI
import WidgetKit

@main
struct HKBusWidgetBundle: WidgetBundle {
    var body: some Widget {
        BusLiveActivityWidget()
    }
}

struct BusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BusLiveActivityAttributes.self) { context in
            // iPhone Lock Screen & StandBy live countdown banner
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(context.attributes.operatorName)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.blue.opacity(0.2), in: Capsule())
                        Text(context.attributes.route)
                            .font(.headline.bold())
                    }
                    Text("\(context.attributes.stopName) → \(context.attributes.destination)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(context.state.etaDate, style: .timer)
                        .font(.title2.monospacedDigit().bold())
                        .multilineTextAlignment(.trailing)
                    Text(context.state.etaDate.formatted(date: .omitted, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .activityBackgroundTint(.black.opacity(0.85))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 4) {
                        Image(systemName: "bus.fill")
                        Text(context.attributes.route)
                            .font(.headline.bold())
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.etaDate, style: .timer)
                        .font(.headline.monospacedDigit().bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("\(context.attributes.stopName) → \(context.attributes.destination)")
                        .font(.caption)
                        .lineLimit(1)
                }
            } compactLeading: {
                Text(context.attributes.route)
                    .font(.caption.bold())
            } compactTrailing: {
                Text(context.state.etaDate, style: .timer)
                    .font(.caption.monospacedDigit().bold())
                    .frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "bus.fill")
            }
        }
    }
}
