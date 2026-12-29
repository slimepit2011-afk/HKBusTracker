import HKBusCore
import SwiftUI
import WidgetKit

// MARK: - Timeline Entry & Provider

struct HKBusETAEntry: TimelineEntry {
    let date: Date
    let stopName: String
    let stopId: String?
    let items: [WidgetPinnedETA]
    let homeName: String?
    let workName: String?
    let alertCount: Int
}

struct HKBusETATimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> HKBusETAEntry {
        HKBusETAEntry(
            date: Date(),
            stopName: "Mong Kok",
            stopId: nil,
            items: [
                WidgetPinnedETA(
                    id: "ph1",
                    busOperator: .kmb,
                    route: "101",
                    destinationEN: "Kennedy Town",
                    destinationTC: "堅尼地城",
                    etaDate: Date().addingTimeInterval(180),
                    secondaryETADates: [Date().addingTimeInterval(780)],
                    stopId: "SAMPLE",
                    stopNameEN: "Mong Kok",
                    stopNameTC: "旺角"
                ),
                WidgetPinnedETA(
                    id: "ph2",
                    busOperator: .citybus,
                    route: "968",
                    destinationEN: "Causeway Bay",
                    destinationTC: "銅鑼灣",
                    etaDate: Date().addingTimeInterval(420),
                    secondaryETADates: [Date().addingTimeInterval(1020)],
                    stopId: "SAMPLE",
                    stopNameEN: "Mong Kok",
                    stopNameTC: "旺角"
                )
            ],
            homeName: "Home",
            workName: "School",
            alertCount: 0
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (HKBusETAEntry) -> Void) {
        let snap = SharedWidgetStore.shared.loadSnapshot()
        if snap.pinnedETAs.isEmpty && context.isPreview {
            completion(placeholder(in: context))
            return
        }
        completion(makeEntry(from: snap, liveItems: nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HKBusETAEntry>) -> Void) {
        Task {
            let snap = SharedWidgetStore.shared.loadSnapshot()
            var liveItems: [WidgetPinnedETA]? = nil

            if let favStop = snap.favoriteStops.first {
                let fetched = await fetchETAsWithTimeout(for: favStop, timeoutSeconds: 5.0)
                if !fetched.isEmpty {
                    let merged = BusETAMerger.mergeGroups(from: fetched)
                    liveItems = merged.prefix(4).compactMap { group in
                        guard let firstDate = group.firstETA.etaDate else { return nil }
                        return WidgetPinnedETA(
                            id: group.id,
                            busOperator: group.firstETA.busOperator,
                            route: group.route,
                            destinationEN: group.destinationEN,
                            destinationTC: group.destinationTC,
                            etaDate: firstDate,
                            secondaryETADates: group.subsequentETAs.compactMap(\.etaDate).prefix(2).map { $0 },
                            stopId: favStop.stopId,
                            stopNameEN: favStop.nameEN,
                            stopNameTC: favStop.nameTC,
                            remarks: group.firstETA.localizedRemarks
                        )
                    }
                }
            }

            let entry = makeEntry(from: snap, liveItems: liveItems)
            let nextRefresh = Date().addingTimeInterval(5 * 60)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private func fetchETAsWithTimeout(for stop: BusStop, timeoutSeconds: Double) async -> [BusETA] {
        await withTaskGroup(of: [BusETA]?.self) { group in
            group.addTask {
                try? await BusAPIService.shared.fetchETAs(for: stop)
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                return nil
            }
            for await result in group {
                group.cancelAll()
                return result ?? []
            }
            return []
        }
    }

    private func makeEntry(from snap: WidgetSnapshot, liveItems: [WidgetPinnedETA]?) -> HKBusETAEntry {
        let items = (liveItems?.isEmpty == false ? liveItems! : snap.pinnedETAs)
        let stopName = items.first?.localizedStopName
            ?? snap.favoriteStops.first?.localizedName
            ?? LocalizationHelper.text(en: "HK Bus Tracker", tc: "香港交通實時導航")
        let stopId = snap.favoriteStops.first?.id ?? items.first?.stopId
        return HKBusETAEntry(
            date: Date(),
            stopName: stopName,
            stopId: stopId,
            items: items,
            homeName: snap.homeName,
            workName: snap.workName,
            alertCount: snap.activeAlertCount
        )
    }
}

// MARK: - Home & Lock Screen Live ETAs Widget

struct HKBusLiveETAsWidget: Widget {
    let kind: String = "HKBusLiveETAsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HKBusETATimelineProvider()) { entry in
            HKBusLiveETAsWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Live Transit ETAs")
        .description("Glance at live arrival times for your favorite stop or pinned routes.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
    }
}

private struct HKBusLiveETAsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HKBusETAEntry

    private var deepLinkURL: URL? {
        guard let stopId = entry.stopId,
              let encoded = stopId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        return URL(string: "hkbus://stop/\(encoded)")
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryInline:
                accessoryInlineView
            default:
                mediumView
            }
        }
        .widgetURL(deepLinkURL)
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "bus.doubledecker.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.tint)
                Text(entry.stopName)
                    .font(.caption2.bold())
                    .lineLimit(1)
            }

            if entry.items.isEmpty {
                Spacer()
                Text("Pin or favorite a stop in app")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(entry.items.prefix(3)) { item in
                    HStack(spacing: 5) {
                        Text(item.route)
                            .font(.caption2.bold())
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(item.busOperator.pinColor, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .foregroundStyle(item.busOperator.badgeTextColor)
                        Spacer(minLength: 2)
                        Text(countdownText(item.etaDate))
                            .font(.caption.monospacedDigit().bold())
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(widgetAccessibilitySummary)
    }

    private var widgetAccessibilitySummary: String {
        guard !entry.items.isEmpty else {
            return "\(entry.stopName). Open HK Bus Tracker and favorite a stop or pin a route."
        }
        let parts = entry.items.prefix(3).map { "\($0.route) to \($0.localizedDestination) in \(countdownText($0.etaDate))" }
        return "\(entry.stopName): \(parts.joined(separator: ", "))"
    }

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label(entry.stopName, systemImage: "bus.doubledecker.fill")
                    .font(.caption.bold())
                    .lineLimit(1)
                Spacer()
                if entry.alertCount > 0 {
                    Label("\(entry.alertCount)", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.bold())
                        .foregroundStyle(.orange)
                }
            }

            if entry.items.isEmpty {
                Spacer()
                Text("Open HK Bus Tracker and favorite a stop or tap the timer icon to show live ETAs here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(entry.items.prefix(3)) { item in
                    HStack(spacing: 8) {
                        Text(item.route)
                            .font(.caption.bold())
                            .frame(minWidth: 44)
                            .padding(.vertical, 3)
                            .background(item.busOperator.pinColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .foregroundStyle(item.busOperator.badgeTextColor)
                        Text("→ \(item.localizedDestination)")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(countdownText(item.etaDate))
                                .font(.caption.monospacedDigit().bold())
                            if let next = item.secondaryETADates.first {
                                let mins = max(0, Int(floor(next.timeIntervalSince(entry.date) / 60.0)))
                                Text("Next \(mins)m")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(widgetAccessibilitySummary)
    }

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.stopName)
                .font(.caption2.bold())
                .lineLimit(1)
            if !entry.items.isEmpty {
                ForEach(entry.items.prefix(2)) { item in
                    HStack {
                        Text("\(item.route) → \(item.localizedDestination)")
                            .font(.caption2)
                            .lineLimit(1)
                        Spacer()
                        Text(countdownText(item.etaDate))
                            .font(.caption2.monospacedDigit().bold())
                    }
                }
            } else {
                Text("No live ETAs")
                    .font(.caption2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(widgetAccessibilitySummary)
    }

    private var accessoryCircularView: some View {
        VStack(spacing: 1) {
            if let first = entry.items.first {
                Text(first.route)
                    .font(.caption2.bold())
                    .lineLimit(1)
                Text(countdownText(first.etaDate))
                    .font(.caption.monospacedDigit().bold())
            } else {
                Image(systemName: "bus.fill")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(widgetAccessibilitySummary)
    }

    private var accessoryInlineView: some View {
        if let first = entry.items.first {
            Text("\(first.route) in \(countdownText(first.etaDate))")
        } else {
            Text("HK Bus Tracker")
        }
    }

    private func countdownText(_ date: Date) -> String {
        let mins = max(0, Int(floor(date.timeIntervalSince(entry.date) / 60.0)))
        return mins == 0 ? "Now" : "\(mins)m"
    }
}

// MARK: - 1-Tap Home / Work Commute Widget

struct HKBusCommuteWidget: Widget {
    let kind: String = "HKBusCommuteWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HKBusETATimelineProvider()) { entry in
            HKBusCommuteWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Quick Commute")
        .description("Launch 1-tap transit navigation to Home or Work/School.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct HKBusCommuteWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HKBusETAEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Quick Commute")
                    .font(.caption.bold())
                Spacer()
                if entry.alertCount > 0 {
                    Label("\(entry.alertCount)", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.bold())
                        .foregroundStyle(.orange)
                }
            }

            if family == .systemMedium {
                HStack(spacing: 10) {
                    commuteTile(
                        title: "Home",
                        subtitle: entry.homeName ?? "Set in app",
                        icon: "house.fill",
                        color: .indigo,
                        url: URL(string: "hkbus://commute/home")!
                    )
                    commuteTile(
                        title: "Work / School",
                        subtitle: entry.workName ?? "Set in app",
                        icon: "briefcase.fill",
                        color: .teal,
                        url: URL(string: "hkbus://commute/work")!
                    )
                }
            } else {
                Link(destination: URL(string: "hkbus://commute/home")!) {
                    HStack(spacing: 6) {
                        Image(systemName: "house.fill").foregroundStyle(.indigo)
                        Text(entry.homeName ?? "Go Home")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(8)
                    .background(.indigo.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Link(destination: URL(string: "hkbus://commute/work")!) {
                    HStack(spacing: 6) {
                        Image(systemName: "briefcase.fill").foregroundStyle(.teal)
                        Text(entry.workName ?? "To Work")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(8)
                    .background(.teal.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    private func commuteTile(title: String, subtitle: String, icon: String, color: Color, url: URL) -> some View {
        Link(destination: url) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(10)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .accessibilityLabel("Commute to \(title), \(subtitle)")
    }
}
