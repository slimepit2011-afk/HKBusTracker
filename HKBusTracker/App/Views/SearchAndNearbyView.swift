import CoreLocation
import HKBusCore
import SwiftUI

/// Top-level V2 sidebar/sheet container with two dedicated modes:
/// 1. **Times (`班次`)**: Search routes/stops across all 5 HK operators, 1-tap Home/Work commute bar, Nearby & Favorites cards.
/// 2. **Trip (`路線規劃`)**: 4-Round RAPTOR multi-leg trip planner with Rain-Smart routing, Octopus fares, and Saved/Recent places.
struct SearchAndNearbyView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case times
        case trip

        var id: String { rawValue }

        var title: String {
            switch self {
            case .times: return LocalizationHelper.text(en: "Times", tc: "班次")
            case .trip:  return LocalizationHelper.text(en: "Trip", tc: "路線規劃")
            }
        }

        var icon: String {
            switch self {
            case .times: return "clock.fill"
            case .trip:  return "point.topleft.down.to.point.bottomright.curvepath"
        }
        }
    }

    enum SubTab: String, CaseIterable, Identifiable {
        case nearby
        case favorites

        var id: String { rawValue }

        var title: String {
            switch self {
            case .nearby:    return LocalizationHelper.text(en: "Nearby", tc: "附近車站")
            case .favorites: return LocalizationHelper.text(en: "Favorites", tc: "收藏")
            }
        }
    }

    @ObservedObject var viewModel: BusMapViewModel
    @ObservedObject var locationManager: LocationManager
    @ObservedObject var favoritesService: FavoritesService
    @ObservedObject private var commuteService = CommuteProfileService.shared
    @ObservedObject private var languageSettings = LanguageSettings.shared
    @ObservedObject private var launchBridge = CommuteLaunchBridge.shared

    @State private var mode: Mode
    @State private var selectedSubTab: SubTab = .nearby
    @State private var pendingCommuteTarget: SavedCommutePlace?
    @State private var pendingSetupSlot: TripPlannerView.SaveSlotMode = .none

    var onSelectStop: (BusStop) -> Void
    var onSelectRoute: (BusRoute) -> Void
    var onStartNavigation: (TripItinerary, Int) -> Void

    init(
        viewModel: BusMapViewModel,
        locationManager: LocationManager,
        favoritesService: FavoritesService,
        initialMode: Mode = .times,
        onSelectStop: @escaping (BusStop) -> Void,
        onSelectRoute: @escaping (BusRoute) -> Void,
        onStartNavigation: @escaping (TripItinerary, Int) -> Void
    ) {
        self.viewModel = viewModel
        self.locationManager = locationManager
        self.favoritesService = favoritesService
        self._mode = State(initialValue: initialMode)
        self.onSelectStop = onSelectStop
        self.onSelectRoute = onSelectRoute
        self.onStartNavigation = onStartNavigation
    }

    var body: some View {
        VStack(spacing: 10) {
            // Top mode bar: Times vs Trip + Language switch (中 / EN)
            HStack(spacing: 8) {
                ForEach(Mode.allCases) { item in
                    let active = mode == item
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            mode = item
                        }
                    } label: {
                        Label(item.title, systemImage: item.icon)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                active ? Color.accentColor : Color.secondary.opacity(0.14),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                            )
                            .foregroundStyle(active ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }

                Button {
                    Task { await viewModel.refreshFullTransitDatabase() }
                } label: {
                    Group {
                        if viewModel.isRefreshingTransitDatabase {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.caption.bold())
                        }
                    }
                    .frame(width: 28, height: 28)
                    .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isRefreshingTransitDatabase)
                .help(LocalizationHelper.text(en: "Refresh all transit stops & routes", tc: "更新全港車站及路線資料庫"))
                .accessibilityLabel(LocalizationHelper.text(en: "Refresh transit database", tc: "更新全港車站及路線資料庫"))

                Button {
                    languageSettings.toggle()
                    Task { await viewModel.refreshCurrentStopETAs() }
                } label: {
                    Text(LocalizationHelper.isTraditionalChinese ? "EN" : "中文")
                        .font(.caption.bold())
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8.5)
                        .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .help(LocalizationHelper.text(en: "Switch to 中文", tc: "Switch to English"))
                .accessibilityLabel(LocalizationHelper.text(en: "Switch language to Traditional Chinese", tc: "切換語言為英文"))
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            // Dedicated full-width Live HKO Weather + Official Warning Icons strip + TD Traffic Alerts
            #if os(macOS)
            HStack(spacing: 6) {
                HKWeatherPillView(userLocation: locationManager.userLocation, fullWidthBanner: true)
                TrafficAlertPillView()
            }
            .padding(.horizontal, 14)
            #endif

            if mode == .times {
                timesModeView
            } else {
                TripPlannerView(
                    viewModel: viewModel,
                    locationManager: locationManager,
                    pendingCommuteTarget: $pendingCommuteTarget,
                    pendingSetupSlot: $pendingSetupSlot,
                    onSelectStop: onSelectStop,
                    onStartNavigation: onStartNavigation
                )
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: favoritesService.favoriteIDs) { _, ids in
            SharedWidgetStore.shared.updateFavoriteStops(viewModel.favoriteStops(matching: ids))
        }
        .onChange(of: launchBridge.pendingAction) { _, action in
            handlePendingLaunchAction(action)
        }
        .onAppear {
            handlePendingLaunchAction(launchBridge.pendingAction)
            SharedWidgetStore.shared.updateFavoriteStops(viewModel.favoriteStops(matching: favoritesService.favoriteIDs))
        }
    }

    private func handlePendingLaunchAction(_ action: PendingLaunchAction?) {
        guard let action else { return }
        switch action {
        case .commuteHome:
            if let home = commuteService.homePlace {
                pendingCommuteTarget = home
                pendingSetupSlot = .none
            } else {
                pendingSetupSlot = .settingHome
            }
            withAnimation(.snappy(duration: 0.2)) { mode = .trip }
            _ = launchBridge.consume()
        case .commuteWork:
            if let work = commuteService.workPlace {
                pendingCommuteTarget = work
                pendingSetupSlot = .none
            } else {
                pendingSetupSlot = .settingWork
            }
            withAnimation(.snappy(duration: 0.2)) { mode = .trip }
            _ = launchBridge.consume()
        case .openStop:
            break // handled in ContentView
        }
    }

    // MARK: - Times Mode

    private var timesModeView: some View {
        VStack(spacing: 10) {
            // Search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.tint)
                TextField(
                    LocalizationHelper.text(
                        en: "Search route (1A, 751, TML) or stop…",
                        tc: "搜尋路線 (如 1A、751、屯馬線) 或車站…"
                    ),
                    text: $viewModel.searchText
                )
                .textFieldStyle(.plain)

                if !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizationHelper.text(en: "Clear search", tc: "清除搜尋"))
                }
            }
            .padding(10)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
            )
            .padding(.horizontal, 14)

            // 1-Tap Quick Commute Pills (if Home or Work saved)
            if commuteService.homePlace != nil || commuteService.workPlace != nil {
                HStack(spacing: 8) {
                    if let home = commuteService.homePlace {
                        quickCommuteChip(
                            icon: "house.fill",
                            color: .indigo,
                            label: LocalizationHelper.text(en: "Go Home", tc: "返屋企"),
                            place: home
                        )
                    }
                    if let work = commuteService.workPlace {
                        quickCommuteChip(
                            icon: "briefcase.fill",
                            color: .teal,
                            label: LocalizationHelper.text(en: "To Work", tc: "返工/學"),
                            place: work
                        )
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
            }

            // 5-Mode Operator Filter Chips (All, KMB, Citybus, Minibus, MTR, Light Rail)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    operatorChip(title: LocalizationHelper.text(en: "All", tc: "全部"), icon: "sparkles", filter: nil)
                    ForEach(BusOperator.allCases, id: \.self) { op in
                        operatorChip(title: op.displayName, icon: op.symbolName, filter: op)
                    }
                    if viewModel.isLoadingStops {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.leading, 4)
                    }
                }
                .padding(.horizontal, 14)
            }

            if viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Picker("", selection: $selectedSubTab) {
                    ForEach(SubTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)

                if selectedSubTab == .nearby {
                    nearbyList
                } else {
                    favoritesList
                }
            } else {
                searchResultsList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func quickCommuteChip(icon: String, color: Color, label: String, place: SavedCommutePlace) -> some View {
        Button {
            pendingCommuteTarget = place
            withAnimation(.snappy(duration: 0.2)) {
                mode = .trip
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption2.bold())
                    .foregroundStyle(color)
                Text("\(label) • \(place.name)")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.3), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label), \(place.name)")
    }

    private func operatorChip(title: String, icon: String, filter: BusOperator?) -> some View {
        let isSelected = viewModel.selectedOperatorFilter == filter
        let bg = isSelected ? (filter?.pinColor ?? .accentColor) : Color.secondary.opacity(0.14)
        let fg = isSelected ? (filter?.badgeTextColor ?? .white) : .primary
        return Button {
            withAnimation(.snappy(duration: 0.18)) {
                viewModel.applyOperatorFilter(filter)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(bg, in: Capsule())
            .foregroundStyle(fg)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(LocalizationHelper.text(en: "Filter operator: \(title)", tc: "篩選營辦商：\(title)"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Card Lists (ScrollView + LazyVStack, zero List button conflicts)

    private var nearbyList: some View {
        let nearby = viewModel.nearestStops(to: locationManager.userLocation)
        return Group {
            if nearby.isEmpty && viewModel.isLoadingStops {
                ProgressView(LocalizationHelper.text(en: "Loading Hong Kong transit stops…", tc: "正在載入全港車站…"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if nearby.isEmpty {
                ContentUnavailableView(
                    LocalizationHelper.text(en: "No Stops Found", tc: "未有車站資料"),
                    systemImage: "mappin.slash",
                    description: Text(viewModel.stopLoadError ?? "")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(nearby, id: \.stop.id) { item in
                            stopCard(item.stop, distance: item.distance)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                }
            }
        }
    }

    private var favoritesList: some View {
        let favs = viewModel.favoriteStops(matching: favoritesService.favoriteIDs)
        return Group {
            if favs.isEmpty {
                ContentUnavailableView(
                    LocalizationHelper.text(en: "No Favorite Stops", tc: "未有收藏車站"),
                    systemImage: "heart",
                    description: Text(
                        LocalizationHelper.text(
                            en: "Tap the heart icon on any stop card or ETA sheet to pin it here.",
                            tc: "點擊車站卡片或詳情頁的心形圖示即可收藏。"
                        )
                    )
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(favs) { stop in
                            let dist = locationManager.userLocation?.distance(from: stop.location)
                            stopCard(stop, distance: dist)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                }
            }
        }
    }

    private var searchResultsList: some View {
        let isDebouncing = viewModel.debouncedSearchText != viewModel.searchText
        let stopResults = viewModel.searchStops(near: locationManager.userLocation)
        let routeResults = viewModel.routeSearchResults
        return Group {
            if isDebouncing && stopResults.isEmpty && routeResults.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if stopResults.isEmpty && routeResults.isEmpty {
                ContentUnavailableView.search(text: viewModel.searchText)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if !routeResults.isEmpty {
                            Text(LocalizationHelper.text(en: "ROUTES • FARES & FIRST/LAST BUS", tc: "路線 • 車費及頭尾班車"))
                                .font(.caption2.bold())
                                .foregroundStyle(.secondary)
                                .padding(.top, 4)

                            ForEach(routeResults) { route in
                                routeCard(route)
                            }
                        }

                        if !stopResults.isEmpty {
                            Text(LocalizationHelper.text(en: "STOPS & STATIONS", tc: "車站及鐵路站"))
                                .font(.caption2.bold())
                                .foregroundStyle(.secondary)
                                .padding(.top, routeResults.isEmpty ? 4 : 10)

                            ForEach(stopResults) { stop in
                                let dist = locationManager.userLocation?.distance(from: stop.location)
                                stopCard(stop, distance: dist)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                }
            }
        }
    }

    private func routeCard(_ route: BusRoute) -> some View {
        Button {
            onSelectRoute(route)
        } label: {
            HStack(spacing: 10) {
                RouteCodePlate(busOperator: route.busOperator, routeCode: route.routeCode)

                VStack(alignment: .leading, spacing: 3) {
                    Text("\(route.localizedOrigin) → \(route.localizedDestination)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        Text(route.busOperator.displayName)
                            .font(.caption2.bold())
                            .foregroundStyle(route.busOperator.pinColor)
                        if let fare = route.formattedFare {
                            FareBadgePill(text: fare)
                        }
                        if let hours = route.formattedServiceHours {
                            Text(hours)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .layoutPriority(1)

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(10)
            .transitCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            LocalizationHelper.text(
                en: "\(route.busOperator.displayName) route \(route.routeCode), from \(route.localizedOrigin) to \(route.localizedDestination)",
                tc: "\(route.busOperator.displayName) \(route.routeCode) 號線，由 \(route.localizedOrigin) 往 \(route.localizedDestination)"
            )
        )
    }

    private func stopCard(_ stop: BusStop, distance: CLLocationDistance?) -> some View {
        HStack(spacing: 10) {
            Button {
                onSelectStop(stop)
            } label: {
                HStack(spacing: 10) {
                    // Operator icon pill
                    ZStack {
                        if stop.isCombinedBusStop {
                            HStack(spacing: 0) {
                                BusOperator.kmb.pinColor
                                BusOperator.citybus.pinColor
                            }
                            .frame(width: 30, height: 30)
                            .clipShape(Circle())
                        } else {
                            Circle()
                                .fill(stop.busOperator.pinColor.opacity(0.18))
                                .frame(width: 30, height: 30)
                        }
                        Image(systemName: stop.busOperator.symbolName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(stop.isCombinedBusStop ? .white : stop.busOperator.pinColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(stop.localizedName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 6) {
                            Text(stop.operators.map(\.displayName).joined(separator: " • "))
                                .font(.caption2.bold())
                                .foregroundStyle(.secondary)
                            if !stop.alternateName.isEmpty && stop.alternateName != stop.localizedName {
                                Text(stop.alternateName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .layoutPriority(1)

                    Spacer(minLength: 4)

                    if let distance {
                        Text(LocalizationHelper.formatDistance(distance))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel({
                let ops = stop.operators.map(\.displayName).joined(separator: ", ")
                let distStr = distance.map { ", \(LocalizationHelper.formatDistance($0))" } ?? ""
                return "\(stop.localizedName), \(ops)\(distStr)"
            }())

            Button {
                favoritesService.toggle(stop)
            } label: {
                let isFav = favoritesService.isFavorite(stop)
                Image(systemName: isFav ? "heart.fill" : "heart")
                    .font(.caption)
                    .foregroundStyle(isFav ? .red : .secondary.opacity(0.7))
                    .padding(4)
            }
            .buttonStyle(.plain)
            .help(LocalizationHelper.text(en: "Favorite Stop", tc: "收藏車站"))
            .accessibilityLabel(
                favoritesService.isFavorite(stop)
                    ? LocalizationHelper.text(en: "Remove \(stop.localizedName) from favorites", tc: "取消收藏 \(stop.localizedName)")
                    : LocalizationHelper.text(en: "Add \(stop.localizedName) to favorites", tc: "收藏 \(stop.localizedName)")
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .transitCard()
    }
}
