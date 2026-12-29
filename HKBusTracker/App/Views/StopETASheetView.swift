import HKBusCore
import SwiftUI

/// V2 Live ETA inspector/sheet for a selected stop or rail station.
/// Groups departures by route (showing next arrival + `+N` expandable subsequent times),
/// supports inline route filtering at busy interchanges, shows Octopus fares, and pins live countdowns & reminders.
struct StopETASheetView: View {
    let stop: BusStop
    @ObservedObject var viewModel: BusMapViewModel
    @ObservedObject var favoritesService: FavoritesService
    @ObservedObject private var notificationService = NotificationService.shared
    @ObservedObject private var liveActivityManager = LiveActivityManager.shared
    @ObservedObject private var languageSettings = LanguageSettings.shared

    var onSelectRoute: ((BusRoute) -> Void)? = nil
    var onClose: () -> Void

    @State private var expandedGroupIDs: Set<String> = []
    @State private var routeFilterQuery: String = ""
    @State private var customReminderETA: BusETA?
    @State private var customLeadMinutes: Int = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerView
            Divider()
            contentView
        }
        .background(.background)
        .onChange(of: stop.id) { _, _ in
            routeFilterQuery = ""
            expandedGroupIDs = []
        }
        .sheet(item: $customReminderETA) { eta in
            CustomReminderSheet(
                eta: eta,
                stop: stop,
                leadMinutes: $customLeadMinutes,
                onSchedule: { mins in
                    Task {
                        await notificationService.scheduleReminder(for: eta, stop: stop, leadMinutes: mins)
                    }
                    customReminderETA = nil
                },
                onCancel: {
                    customReminderETA = nil
                }
            )
            #if os(iOS)
            .presentationDetents([.height(260)])
            #endif
        }
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(stop.operators, id: \.self) { op in
                        OperatorBadgePill(busOperator: op)
                    }
                }

                Spacer()

                Button {
                    favoritesService.toggle(stop)
                } label: {
                    Image(systemName: favoritesService.isFavorite(stop) ? "heart.fill" : "heart")
                        .foregroundStyle(favoritesService.isFavorite(stop) ? .red : .secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .help(LocalizationHelper.text(en: "Toggle Favorite", tc: "收藏車站"))
                .accessibilityLabel(
                    favoritesService.isFavorite(stop)
                        ? LocalizationHelper.text(en: "Remove \(stop.localizedName) from favorites", tc: "取消收藏 \(stop.localizedName)")
                        : LocalizationHelper.text(en: "Add \(stop.localizedName) to favorites", tc: "收藏 \(stop.localizedName)")
                )

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LocalizationHelper.text(en: "Close stop details", tc: "關閉車站詳情"))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(stop.localizedName)
                    .font(.headline)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                if !stop.alternateName.isEmpty && stop.alternateName != stop.localizedName {
                    Text(stop.alternateName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 8) {
                if viewModel.isLoadingETAs {
                    ProgressView()
                        .controlSize(.small)
                }
                if let updated = viewModel.lastETARefresh {
                    Text(
                        LocalizationHelper.text(
                            en: "Auto-refresh 30s • Updated \(updated.formatted(date: .omitted, time: .shortened))",
                            tc: "每30秒自動更新 • \(updated.formatted(date: .omitted, time: .shortened))"
                        )
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                } else {
                    Text(LocalizationHelper.text(en: "Fetching live ETAs…", tc: "正在載入實時到站時間…"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    Task { await viewModel.refreshCurrentStopETAs() }
                } label: {
                    Label(
                        LocalizationHelper.text(en: "Refresh", tc: "更新"),
                        systemImage: "arrow.clockwise"
                    )
                    .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isLoadingETAs)
                .accessibilityLabel(LocalizationHelper.text(en: "Refresh arrival times", tc: "更新到站時間"))
            }

            if !stop.busOperator.isRailOrWater {
                Text(
                    LocalizationHelper.text(
                        en: "Showing -30s early safety buffer • Joint KMB+CTB routes merged",
                        tc: "已提早 30 秒顯示 • 九巴/城巴聯營路線已合併顯示"
                    )
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            // Quick inline filter bar when a stop serves many routes
            if Set(viewModel.etas.map { "\($0.busOperator.rawValue):\($0.route)" }).count > 5 {
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(
                        LocalizationHelper.text(
                            en: "Filter routes at this stop…",
                            tc: "篩選此站路線或目的地…"
                        ),
                        text: $routeFilterQuery
                    )
                    .textFieldStyle(.plain)
                    .font(.caption)

                    if !routeFilterQuery.isEmpty {
                        Button {
                            routeFilterQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(LocalizationHelper.text(en: "Clear route filter", tc: "清除路線篩選"))
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if let tracked = liveActivityManager.trackedBus {
                Label(
                    LocalizationHelper.text(
                        en: "Live pinned: \(tracked.busOperator.displayName) \(tracked.route)",
                        tc: "已釘選實時倒數：\(tracked.busOperator.displayName) \(tracked.route)"
                    ),
                    systemImage: "timer.circle.fill"
                )
                .font(.caption2.weight(.medium))
                .foregroundStyle(.blue)
            }

            if let note = notificationService.lastScheduledMessage {
                Label(note, systemImage: "bell.badge.fill")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.tint)
            }
        }
        .padding(14)
    }

    private var filteredETAs: [BusETA] {
        let q = routeFilterQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return viewModel.etas }
        return viewModel.etas.filter {
            $0.route.lowercased().contains(q)
                || $0.destinationEN.lowercased().contains(q)
                || $0.destinationTC.lowercased().contains(q)
        }
    }

    @ViewBuilder
    private var contentView: some View {
        if let error = viewModel.etaError, viewModel.etas.isEmpty {
            ContentUnavailableView {
                Label(
                    LocalizationHelper.text(en: "Unable to Load ETAs", tc: "無法載入到站時間"),
                    systemImage: "wifi.exclamationmark"
                )
            } description: {
                Text(error)
            } actions: {
                Button(LocalizationHelper.text(en: "Retry", tc: "重試")) {
                    Task { await viewModel.refreshCurrentStopETAs() }
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.etas.isEmpty && !viewModel.isLoadingETAs {
            ContentUnavailableView(
                LocalizationHelper.text(en: "No Upcoming Departures", tc: "暫無即將到達班次"),
                systemImage: "bus",
                description: Text(
                    LocalizationHelper.text(
                        en: "No departures scheduled in the near term for this stop.",
                        tc: "此站暫時沒有即將開出的班次。"
                    )
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 9) {
                        let pool = filteredETAs
                        let groups = BusETAMerger.mergeGroups(
                            from: pool,
                            pinnedRouteKeys: favoritesService.pinnedRouteKeys
                        )
                        ForEach(groups) { group in
                            groupRow(group, referenceDate: context.date)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func groupRow(_ group: MergedETAGroup, referenceDate: Date) -> some View {
        let matchedRoute = viewModel.routeMetadata(for: group.firstETA)
        let alerts = TrafficAlertService.shared.alertsAffecting(routeCode: group.route, busOperator: group.primaryOperator)
        return GroupedETARowView(
            group: group,
            stop: stop,
            matchedRoute: matchedRoute,
            trafficAlerts: alerts,
            referenceDate: referenceDate,
            isExpanded: expandedGroupIDs.contains(group.id),
            favoritesService: favoritesService,
            notificationService: notificationService,
            liveActivityManager: liveActivityManager,
            onToggleExpand: {
                withAnimation(.snappy(duration: 0.22)) {
                    if expandedGroupIDs.contains(group.id) {
                        expandedGroupIDs.remove(group.id)
                    } else {
                        expandedGroupIDs.insert(group.id)
                    }
                }
            },
            onOpenRouteMap: matchedRoute.flatMap { route in
                onSelectRoute.map { cb in { cb(route) } }
            },
            onRequestCustomReminder: { eta in
                customLeadMinutes = max(1, min(10, (eta.minutesRemaining() ?? 10) - 1))
                customReminderETA = eta
            }
        )
    }
}

private struct GroupedETARowView: View {
    let group: MergedETAGroup
    let stop: BusStop
    let matchedRoute: BusRoute?
    let trafficAlerts: [TrafficAlert]
    let referenceDate: Date
    let isExpanded: Bool
    @ObservedObject var favoritesService: FavoritesService
    @ObservedObject var notificationService: NotificationService
    @ObservedObject var liveActivityManager: LiveActivityManager
    var onToggleExpand: () -> Void
    var onOpenRouteMap: (() -> Void)?
    var onRequestCustomReminder: (BusETA) -> Void

    var body: some View {
        let isPinned = favoritesService.isRoutePinned(group.firstETA)
        let mins = group.firstETA.minutesRemaining(from: referenceDate)

        VStack(alignment: .leading, spacing: 7) {
            // Tier 1: Route plate + full destination + ETA countdown
            Button {
                if !group.subsequentETAs.isEmpty {
                    onToggleExpand()
                }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    if group.isJointOperated {
                        JointRouteCodePlate(routeCode: group.route, large: true)
                    } else {
                        RouteCodePlate(
                            busOperator: group.firstETA.busOperator,
                            routeCode: group.firstETA.route,
                            large: true
                        )
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(
                            LocalizationHelper.text(
                                en: "To \(group.localizedDestination)",
                                tc: "往 \(group.localizedDestination)"
                            )
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                        if group.isJointOperated || group.firstETA.isEstimated || !trafficAlerts.isEmpty || !group.firstETA.localizedRemarks.isEmpty {
                            HStack(spacing: 5) {
                                if group.isJointOperated {
                                    Text(LocalizationHelper.text(en: "Joint", tc: "聯營"))
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Color.purple.opacity(0.16), in: Capsule())
                                        .foregroundStyle(.purple)
                                        .fixedSize()
                                }

                                if group.firstETA.isEstimated {
                                    Text(LocalizationHelper.text(en: "Est.", tc: "預計"))
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Color.orange.opacity(0.16), in: Capsule())
                                        .foregroundStyle(.orange)
                                        .fixedSize()
                                }

                                if !trafficAlerts.isEmpty {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                        .accessibilityLabel(LocalizationHelper.text(en: "Traffic alert affecting this route", tc: "此路線受交通消息影響"))
                                }

                                if !group.firstETA.localizedRemarks.isEmpty {
                                    Text(group.firstETA.localizedRemarks)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .layoutPriority(1)

                    Spacer(minLength: 6)

                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 5) {
                            if let mins, mins <= 2 {
                                ImminentArrivalDot()
                            }
                            Text(group.firstETA.formattedCountdown(from: referenceDate))
                                .font(.subheadline.monospacedDigit().bold())
                                .foregroundStyle((mins ?? 99) <= 1 ? .green : .primary)
                                .lineLimit(1)
                        }

                        if let etaDate = group.firstETA.etaDate {
                            Text(etaDate.formatted(date: .omitted, time: .shortened))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel({
                let opNames = group.operators.map(\.displayName).joined(separator: " & ")
                let countdown = group.firstETA.formattedCountdown(from: referenceDate)
                let estText = group.firstETA.isEstimated ? LocalizationHelper.text(en: ", estimated headway", tc: "，預計班距") : ""
                let fareText = matchedRoute?.formattedFare.map { ", \($0)" } ?? ""
                let moreText = group.subsequentETAs.isEmpty ? "" : LocalizationHelper.text(en: ", \(group.subsequentETAs.count) more departures", tc: "，另有 \(group.subsequentETAs.count) 班")
                return LocalizationHelper.text(
                    en: "\(opNames) \(group.route) to \(group.localizedDestination), \(countdown)\(estText)\(fareText)\(moreText)",
                    tc: "\(opNames) \(group.route) 往 \(group.localizedDestination)，\(countdown)\(estText)\(fareText)\(moreText)"
                )
            }())

            // Tier 2: Metadata pills + action buttons
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    if group.isJointOperated {
                        OperatorBadgePill(busOperator: group.firstETA.busOperator, compact: true)
                    }
                    if let fare = matchedRoute?.formattedFare {
                        FareBadgePill(text: fare)
                    }
                    if !group.subsequentETAs.isEmpty {
                        Button {
                            onToggleExpand()
                        } label: {
                            HStack(spacing: 3) {
                                Text("+\(group.subsequentETAs.count)")
                                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                    .font(.caption2.bold())
                            }
                            .font(.caption2.bold())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(.quaternary, in: Capsule())
                            .foregroundStyle(.secondary)
                            .fixedSize()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            LocalizationHelper.text(
                                en: isExpanded ? "Hide subsequent departures" : "Show \(group.subsequentETAs.count) more departures",
                                tc: isExpanded ? "隱藏後續班次" : "顯示另外 \(group.subsequentETAs.count) 班次"
                            )
                        )
                    }
                }

                Spacer(minLength: 8)

                HStack(spacing: 12) {
                    // Open full route polyline & timetable
                    if let onOpenRouteMap {
                        Button {
                            onOpenRouteMap()
                        } label: {
                            Image(systemName: "map")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(LocalizationHelper.text(en: "Show full route on map", tc: "在地圖顯示完整路線"))
                        .accessibilityLabel(LocalizationHelper.text(en: "Show route \(group.route) on map", tc: "在地圖顯示 \(group.route) 路線"))
                    }

                    // Pin route to top
                    Button {
                        favoritesService.togglePinnedRoute(group.firstETA)
                    } label: {
                        Image(systemName: isPinned ? "star.fill" : "star")
                            .foregroundStyle(isPinned ? .yellow : .secondary)
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .help(LocalizationHelper.text(en: "Pin route to top", tc: "置頂此路線"))
                    .accessibilityLabel(
                        isPinned
                            ? LocalizationHelper.text(en: "Unpin route \(group.route)", tc: "取消置頂 \(group.route)")
                            : LocalizationHelper.text(en: "Pin route \(group.route) to top", tc: "置頂 \(group.route)")
                    )

                    // Pin live countdown to Menu Bar (macOS) / Lock Screen & Dynamic Island (iOS)
                    if group.firstETA.etaDate != nil {
                        let tracking = liveActivityManager.isTracking(group.firstETA)
                        Button {
                            if tracking {
                                liveActivityManager.stopTracking()
                            } else {
                                liveActivityManager.startTracking(
                                    eta: group.firstETA,
                                    stop: stop,
                                    allGroupETAs: group.departures
                                )
                            }
                        } label: {
                            Image(systemName: tracking ? "timer.circle.fill" : "timer")
                                .foregroundStyle(tracking ? .blue : .secondary)
                                .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                        .help(
                            LocalizationHelper.text(
                                en: "Live countdown (Menu Bar / Lock Screen)",
                                tc: "實時倒數（選單列 / 鎖定畫面）"
                            )
                        )
                        .accessibilityLabel(
                            tracking
                                ? LocalizationHelper.text(en: "Stop live countdown for \(group.route)", tc: "停止 \(group.route) 實時倒數")
                                : LocalizationHelper.text(en: "Start live countdown for \(group.route)", tc: "釘選 \(group.route) 實時倒數")
                        )
                    }

                    reminderMenu(for: group.firstETA)
                }
                .fixedSize()
            }

            if isExpanded && !group.subsequentETAs.isEmpty {
                Divider()
                    .padding(.vertical, 2)
                VStack(spacing: 6) {
                    ForEach(group.subsequentETAs) { nextETA in
                        HStack(spacing: 8) {
                            if group.isJointOperated {
                                OperatorBadgePill(busOperator: nextETA.busOperator, compact: true)
                            } else {
                                Text(LocalizationHelper.text(en: "Next", tc: "下班"))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(minWidth: 52)
                            }

                            if !nextETA.localizedRemarks.isEmpty {
                                Text(nextETA.localizedRemarks)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            } else if let hours = matchedRoute?.formattedServiceHours {
                                Text(hours)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 1) {
                                let nMins = nextETA.minutesRemaining(from: referenceDate)
                                Text(nextETA.formattedCountdown(from: referenceDate))
                                    .font(.caption.monospacedDigit().bold())
                                    .foregroundStyle((nMins ?? 99) <= 1 ? .green : .primary)

                                if let etaDate = nextETA.etaDate {
                                    Text(etaDate.formatted(date: .omitted, time: .shortened))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .fixedSize(horizontal: true, vertical: false)

                            reminderMenu(for: nextETA)
                        }
                        .padding(.vertical, 2)
                        .padding(.leading, 4)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(10)
        .transitCard(highlighted: isPinned, accent: .yellow)
    }

    @ViewBuilder
    private func reminderMenu(for eta: BusETA) -> some View {
        if eta.etaDate != nil {
            let isScheduled = notificationService.scheduledETAIDs.contains(eta.id)
            Menu {
                if isScheduled {
                    Button(role: .destructive) {
                        notificationService.cancelReminder(for: eta)
                    } label: {
                        Label(
                            LocalizationHelper.text(en: "Cancel Reminder", tc: "取消提示"),
                            systemImage: "bell.slash"
                        )
                    }
                } else {
                    let remaining = eta.minutesRemaining(from: referenceDate) ?? 0
                    ForEach([5, 15, 20], id: \.self) { lead in
                        Button {
                            Task {
                                await notificationService.scheduleReminder(for: eta, stop: stop, leadMinutes: lead)
                            }
                        } label: {
                            Text(
                                LocalizationHelper.text(
                                    en: "Remind \(lead) min before",
                                    tc: "到站前 \(lead) 分鐘提示"
                                )
                            )
                        }
                        .disabled(remaining <= lead)
                    }
                    Divider()
                    Button {
                        onRequestCustomReminder(eta)
                    } label: {
                        Label(
                            LocalizationHelper.text(en: "Custom time…", tc: "自訂時間…"),
                            systemImage: "slider.horizontal.3"
                        )
                    }
                }
            } label: {
                Image(systemName: isScheduled ? "bell.fill" : "bell")
                    .foregroundStyle(isScheduled ? .orange : .secondary)
                    .font(.subheadline)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(LocalizationHelper.text(en: "Remind me for this departure", tc: "設定到站提示"))
            .accessibilityLabel(LocalizationHelper.text(en: "Set arrival reminder for \(eta.route)", tc: "為 \(eta.route) 設定到站提示"))
        }
    }
}

private struct CustomReminderSheet: View {
    let eta: BusETA
    let stop: BusStop
    @Binding var leadMinutes: Int
    var onSchedule: (Int) -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(
                LocalizationHelper.text(
                    en: "Custom Reminder • \(eta.busOperator.displayName) \(eta.route)",
                    tc: "自訂提示 • \(eta.busOperator.displayName) \(eta.route)"
                )
            )
            .font(.headline)

            Text(
                LocalizationHelper.text(
                    en: "At \(stop.localizedName) → \(eta.localizedDestination)",
                    tc: "於 \(stop.localizedName) 往 \(eta.localizedDestination)"
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            Stepper(value: $leadMinutes, in: 1...120) {
                Text(
                    LocalizationHelper.text(
                        en: "Notify \(leadMinutes) min before arrival",
                        tc: "到站前 \(leadMinutes) 分鐘提示"
                    )
                )
                .font(.subheadline.weight(.medium))
            }

            HStack {
                Spacer()
                Button(LocalizationHelper.text(en: "Cancel", tc: "取消"), role: .cancel) {
                    onCancel()
                }
                Button(LocalizationHelper.text(en: "Set Reminder", tc: "設定提示")) {
                    onSchedule(leadMinutes)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 320)
    }
}
