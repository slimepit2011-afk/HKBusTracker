import CoreLocation
import HKBusCore
import MapKit
import SwiftUI

/// V2 Multi-Leg A-to-B Trip Planner across all 5 HK modes (`KMB`, `Citybus`, `Minibus`, `MTR`, `Light Rail`),
/// featuring 1-tap `Home / Work` commute cards, `Recent Places`, `Rain-Smart` sheltered routing,
/// 4-way sorting (`Fastest`, `Least Walk`, `Fewest Transfers`, `Cheapest`), and Octopus fare estimates.
struct TripPlannerView: View {
    enum SaveSlotMode: Equatable {
        case none
        case settingHome
        case settingWork
    }

    @ObservedObject var viewModel: BusMapViewModel
    @ObservedObject var locationManager: LocationManager
    @Binding var pendingCommuteTarget: SavedCommutePlace?
    @Binding var pendingSetupSlot: SaveSlotMode

    @ObservedObject private var planner = TripPlannerService.shared
    @ObservedObject private var nav = TripNavigationManager.shared
    @ObservedObject private var commuteService = CommuteProfileService.shared
    @ObservedObject private var weatherService = WeatherService.shared
    @ObservedObject private var languageSettings = LanguageSettings.shared

    @State private var destinationQuery: String = ""
    @State private var selectedDestinationName: String?
    @State private var selectedDestinationCoord: CLLocationCoordinate2D?
    @State private var selectedDestinationSubtitle: String = ""
    @State private var suppressNextQueryReset: Bool = false
    @State private var inspectedItinerary: TripItinerary?
    @State private var saveSlotMode: SaveSlotMode = .none

    var onSelectStop: (BusStop) -> Void
    var onStartNavigation: (TripItinerary, Int) -> Void

    private var searchBoxPlaceholder: String {
        switch saveSlotMode {
        case .settingHome:
            return LocalizationHelper.text(en: "Search your Home address or estate…", tc: "搜尋你的屋企地址或屋苑…")
        case .settingWork:
            return LocalizationHelper.text(en: "Search your Work or School…", tc: "搜尋你的公司或學校…")
        case .none:
            return LocalizationHelper.text(
                en: "Where to? (e.g. Langham Place, La Salle, Airport)…",
                tc: "想去邊？(如 朗豪坊、喇沙書院、機場)…"
            )
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            // Destination search bar
            HStack(spacing: 8) {
                Image(systemName: saveSlotMode == .none ? "magnifyingglass" : (saveSlotMode == .settingHome ? "house.fill" : "briefcase.fill"))
                    .foregroundStyle(saveSlotMode == .none ? Color.accentColor : .orange)

                TextField(searchBoxPlaceholder, text: $destinationQuery)
                    .textFieldStyle(.plain)
                    .onChange(of: destinationQuery) { _, newValue in
                        if suppressNextQueryReset {
                            suppressNextQueryReset = false
                            return
                        }
                        selectedDestinationName = nil
                        selectedDestinationCoord = nil
                        inspectedItinerary = nil
                        planner.previewedItinerary = nil
                        let searchRegion = locationManager.userLocation.map {
                            MKCoordinateRegion(
                                center: $0.coordinate,
                                span: MKCoordinateSpan(latitudeDelta: 0.25, longitudeDelta: 0.30)
                            )
                        } ?? BusMapViewModel.hongKongDefaultRegion
                        planner.searchDestinations(query: newValue, near: searchRegion)
                    }

                if !destinationQuery.isEmpty || saveSlotMode != .none {
                    Button {
                        clearSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizationHelper.text(en: "Clear destination", tc: "清除目的地"))
                }
            }
            .padding(10)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(saveSlotMode == .none ? Color.primary.opacity(0.08) : Color.orange.opacity(0.6), lineWidth: 1)
            )
            .padding(.horizontal, 14)

            if locationManager.userLocation == nil {
                Label(
                    LocalizationHelper.text(
                        en: "Using Tsim Sha Tsui as starting point — enable Location for current GPS.",
                        tc: "未取得定位，暫以尖沙咀為起點（請開啟定位權限）。"
                    ),
                    systemImage: "location.slash"
                )
                .font(.caption2.weight(.medium))
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
            }

            if planner.isPlanning {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(
                        LocalizationHelper.text(
                            en: "Planning & fact-checking Bus + MTR + Light Rail + Minibus routes…",
                            tc: "正在規劃並核實巴士、港鐵、輕鐵及小巴多程路線…"
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if selectedDestinationName == nil {
                destinationSuggestionsView
            } else if let err = planner.planError {
                ContentUnavailableView {
                    Label(
                        LocalizationHelper.text(en: "No Routes Found", tc: "找不到合適路線"),
                        systemImage: "map"
                    )
                } description: {
                    Text(err)
                } actions: {
                    Button(LocalizationHelper.text(en: "New Search", tc: "重新搜尋")) {
                        clearSearch()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if let inspected = inspectedItinerary {
                TripItineraryDetailView(
                    itinerary: inspected,
                    locationManager: locationManager,
                    isAlreadyNavigating: nav.isNavigating,
                    onSelectStop: onSelectStop,
                    onSelectAndNavigate: { alertStops in
                        planner.previewedItinerary = nil
                        inspectedItinerary = nil
                        onStartNavigation(inspected, alertStops)
                    },
                    onBack: {
                        planner.previewedItinerary = nil
                        inspectedItinerary = nil
                    }
                )
            } else {
                itinerariesResultsView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            consumePendingCommuteTarget()
            if let snap = weatherService.snapshot, snap.shouldRecommendShelteredRouting, selectedDestinationName == nil {
                planner.preferSheltered = true
            }
        }
        .onChange(of: pendingCommuteTarget) { _, _ in
            consumePendingCommuteTarget()
        }
        .onChange(of: pendingSetupSlot) { _, newSlot in
            if newSlot != .none {
                saveSlotMode = newSlot
                pendingSetupSlot = .none
            }
        }
    }

    private func consumePendingCommuteTarget() {
        if pendingSetupSlot != .none {
            saveSlotMode = pendingSetupSlot
            pendingSetupSlot = .none
        }
        guard let target = pendingCommuteTarget else { return }
        pendingCommuteTarget = nil
        planDirectly(to: target.name, subtitle: target.subtitle, coordinate: target.coordinate)
    }

    private func clearSearch() {
        destinationQuery = ""
        selectedDestinationName = nil
        selectedDestinationCoord = nil
        selectedDestinationSubtitle = ""
        saveSlotMode = .none
        inspectedItinerary = nil
        planner.previewedItinerary = nil
        planner.searchDestinations(query: "", near: BusMapViewModel.hongKongDefaultRegion)
    }

    // MARK: - Empty / Autocomplete State

    @ViewBuilder
    private var destinationSuggestionsView: some View {
        if destinationQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 1-Tap Home & Work/School Cards
                    Text(LocalizationHelper.text(en: "1-TAP SMART COMMUTE", tc: "一鍵智能通勤"))
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        commuteSlotCard(
                            title: LocalizationHelper.text(en: "Home", tc: "屋企"),
                            icon: "house.fill",
                            tint: .indigo,
                            saved: commuteService.homePlace,
                            onTapSaved: { place in
                                planDirectly(to: place.name, subtitle: place.subtitle, coordinate: place.coordinate)
                            },
                            onSetup: {
                                saveSlotMode = .settingHome
                            },
                            onClear: {
                                commuteService.clearHome()
                            }
                        )

                        commuteSlotCard(
                            title: LocalizationHelper.text(en: "Work / School", tc: "公司 / 學校"),
                            icon: "briefcase.fill",
                            tint: .teal,
                            saved: commuteService.workPlace,
                            onTapSaved: { place in
                                planDirectly(to: place.name, subtitle: place.subtitle, coordinate: place.coordinate)
                            },
                            onSetup: {
                                saveSlotMode = .settingWork
                            },
                            onClear: {
                                commuteService.clearWork()
                            }
                        )
                    }

                    // Rain-Smart Status Card
                    rainSmartToggleBanner(replanOnToggle: false)

                    // Recent Destinations
                    if !commuteService.recentPlaces.isEmpty {
                        HStack {
                            Text(LocalizationHelper.text(en: "RECENT PLACES", tc: "最近搜尋目的地"))
                                .font(.caption2.bold())
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(LocalizationHelper.text(en: "Clear", tc: "清除")) {
                                commuteService.clearRecents()
                            }
                            .font(.caption2)
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }

                        VStack(spacing: 7) {
                            ForEach(commuteService.recentPlaces) { place in
                                Button {
                                    planDirectly(to: place.name, subtitle: place.subtitle, coordinate: place.coordinate)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(place.name)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            if !place.subtitle.isEmpty {
                                                Text(place.subtitle)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(10)
                                    .transitCard()
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Quick HK Landmark Presets
                    Text(LocalizationHelper.text(en: "POPULAR HK HUBS", tc: "熱門香港地點"))
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(Self.popularLandmarks, id: \.nameEN) { hub in
                            let label = LocalizationHelper.text(en: hub.nameEN, tc: hub.nameTC)
                            Button {
                                planDirectly(
                                    to: label,
                                    subtitle: "Hong Kong",
                                    coordinate: CLLocationCoordinate2D(latitude: hub.lat, longitude: hub.lon)
                                )
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: hub.icon)
                                        .font(.caption)
                                        .foregroundStyle(.tint)
                                    Text(label)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .transitCard()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
        } else if planner.isSearchingDestinations && planner.completions.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if planner.completions.isEmpty {
            ContentUnavailableView.search(text: destinationQuery)
        } else {
            ScrollView {
                LazyVStack(spacing: 7) {
                    if saveSlotMode != .none {
                        Label(
                            saveSlotMode == .settingHome
                                ? LocalizationHelper.text(en: "Tap a place below to save as Home", tc: "點擊下方地點設定為「屋企」")
                                : LocalizationHelper.text(en: "Tap a place below to save as Work / School", tc: "點擊下方地點設定為「公司 / 學校」"),
                            systemImage: "sparkles"
                        )
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 2)
                    }

                    ForEach(planner.completions, id: \.self) { completion in
                        Button {
                            selectCompletion(completion)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundStyle(.red)
                                    .font(.title3)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(completion.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if !completion.subtitle.isEmpty {
                                        Text(completion.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(10)
                            .transitCard()
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
        }
    }

    private func commuteSlotCard(
        title: String,
        icon: String,
        tint: Color,
        saved: SavedCommutePlace?,
        onTapSaved: @escaping (SavedCommutePlace) -> Void,
        onSetup: @escaping () -> Void,
        onClear: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Button {
                if let saved {
                    onTapSaved(saved)
                } else {
                    onSetup()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.subheadline.bold())
                        .foregroundStyle(tint)
                        .frame(width: 28, height: 28)
                        .background(tint.opacity(0.15), in: Circle())

                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.caption.bold())
                            .foregroundStyle(.primary)
                        Text(saved?.name ?? LocalizationHelper.text(en: "Tap to set", tc: "點擊設定"))
                            .font(.caption2)
                            .foregroundStyle(saved != nil ? .secondary : tint)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(saved.map { "\(title): \($0.name)" } ?? LocalizationHelper.text(en: "Set \(title)", tc: "設定\(title)"))

            if saved != nil {
                Button {
                    onClear()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LocalizationHelper.text(en: "Clear \(title)", tc: "清除\(title)"))
            }
        }
        .padding(9)
        .transitCard(highlighted: saved != nil, accent: tint)
    }

    private func rainSmartToggleBanner(replanOnToggle: Bool) -> some View {
        Button {
            planner.preferSheltered.toggle()
            if replanOnToggle, let name = selectedDestinationName, let coord = selectedDestinationCoord {
                runPlan(to: name, coordinate: coord)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: planner.preferSheltered ? "umbrella.fill" : "umbrella")
                    .font(.subheadline)
                    .foregroundStyle(planner.preferSheltered ? .cyan : .secondary)

                VStack(alignment: .leading, spacing: 1) {
                    Text(
                        LocalizationHelper.text(
                            en: "Rain-Smart / Sheltered Priority",
                            tc: "避雨遮蔭優先 (港鐵/少步行)"
                        )
                    )
                    .font(.caption.bold())
                    .foregroundStyle(.primary)

                    Text(
                        LocalizationHelper.text(
                            en: "Prioritizes MTR/Rail & shorter outdoor walks",
                            tc: "優先選擇鐵路及較短戶外步行轉乘"
                        )
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Text(planner.preferSheltered ? "ON" : "OFF")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(planner.preferSheltered ? Color.cyan : Color.secondary.opacity(0.2), in: Capsule())
                    .foregroundStyle(planner.preferSheltered ? .black : .secondary)
            }
            .padding(10)
            .transitCard(highlighted: planner.preferSheltered, accent: .cyan)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(LocalizationHelper.text(en: "Rain-Smart sheltered routing", tc: "避雨遮蔭優先路線"))
        .accessibilityValue(planner.preferSheltered ? LocalizationHelper.text(en: "On", tc: "開啟") : LocalizationHelper.text(en: "Off", tc: "關閉"))
    }

    private func selectCompletion(_ completion: MKLocalSearchCompletion) {
        let activeSlot = saveSlotMode
        Task {
            guard let resolved = await planner.resolveCompletion(completion) else {
                return
            }
            if activeSlot == .settingHome {
                commuteService.setHome(name: resolved.name, subtitle: resolved.subtitle, coordinate: resolved.coordinate)
                clearSearch()
                return
            } else if activeSlot == .settingWork {
                commuteService.setWork(name: resolved.name, subtitle: resolved.subtitle, coordinate: resolved.coordinate)
                clearSearch()
                return
            }
            planDirectly(to: resolved.name, subtitle: resolved.subtitle, coordinate: resolved.coordinate)
        }
    }

    private func planDirectly(to name: String, subtitle: String, coordinate: CLLocationCoordinate2D) {
        suppressNextQueryReset = true
        saveSlotMode = .none
        selectedDestinationName = name
        selectedDestinationSubtitle = subtitle
        selectedDestinationCoord = coordinate
        destinationQuery = name
        commuteService.recordRecent(name: name, subtitle: subtitle, coordinate: coordinate)
        runPlan(to: name, coordinate: coordinate)
    }

    private func runPlan(to name: String, coordinate: CLLocationCoordinate2D) {
        let origin = locationManager.userLocation?.coordinate
            ?? BusMapViewModel.hongKongDefaultRegion.center
        Task {
            await planner.planTrip(
                from: origin,
                to: coordinate,
                destinationName: name,
                allStops: viewModel.allStops,
                routesById: viewModel.routesById,
                routeStopsGraph: viewModel.routeStopsGraph
            )
        }
    }

    // MARK: - Results List with Sort Pills & Save Shortcuts

    private var itinerariesResultsView: some View {
        VStack(spacing: 8) {
            // Sort option chips + Rain-Smart pill + Save as Home/Work
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(TripSortOption.allCases) { opt in
                        let selected = planner.sortOption == opt
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                planner.sortOption = opt
                            }
                        } label: {
                            Label(opt.localizedTitle, systemImage: opt.icon)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5.5)
                                .background(selected ? Color.accentColor : Color.secondary.opacity(0.14), in: Capsule())
                                .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(LocalizationHelper.text(en: "Sort by \(opt.localizedTitle)", tc: "排序：\(opt.localizedTitle)"))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }

                    Button {
                        planner.preferSheltered.toggle()
                        if let name = selectedDestinationName, let coord = selectedDestinationCoord {
                            runPlan(to: name, coordinate: coord)
                        }
                    } label: {
                        Label(
                            LocalizationHelper.text(en: "Rain-Smart", tc: "避雨"),
                            systemImage: planner.preferSheltered ? "umbrella.fill" : "umbrella"
                        )
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5.5)
                        .background(planner.preferSheltered ? Color.cyan : Color.secondary.opacity(0.14), in: Capsule())
                        .foregroundStyle(planner.preferSheltered ? .black : .primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizationHelper.text(en: "Rain-Smart sheltered routing", tc: "避雨遮蔭優先"))
                    .accessibilityValue(planner.preferSheltered ? LocalizationHelper.text(en: "On", tc: "開啟") : LocalizationHelper.text(en: "Off", tc: "關閉"))

                    if let name = selectedDestinationName, let coord = selectedDestinationCoord {
                        Menu {
                            Button {
                                commuteService.setHome(name: name, subtitle: selectedDestinationSubtitle, coordinate: coord)
                            } label: {
                                Label(LocalizationHelper.text(en: "Save as Home", tc: "設為屋企"), systemImage: "house.fill")
                            }
                            Button {
                                commuteService.setWork(name: name, subtitle: selectedDestinationSubtitle, coordinate: coord)
                            } label: {
                                Label(LocalizationHelper.text(en: "Save as Work / School", tc: "設為公司/學校"), systemImage: "briefcase.fill")
                            }
                        } label: {
                            Label(LocalizationHelper.text(en: "Save", tc: "儲存"), systemImage: "bookmark")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5.5)
                                .background(Color.secondary.opacity(0.14), in: Capsule())
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
                .padding(.horizontal, 14)
            }

            ScrollView {
                LazyVStack(spacing: 11) {
                    ForEach(planner.sortedItineraries) { itinerary in
                        ItineraryCardView(
                            itinerary: itinerary,
                            onSelectStop: onSelectStop,
                            onInspectRoute: {
                                planner.previewedItinerary = itinerary
                                inspectedItinerary = itinerary
                                Task { await planner.enrichRoadGeometry(for: itinerary) }
                            },
                            onStartNavigation: {
                                planner.previewedItinerary = nil
                                onStartNavigation(itinerary, 1)
                            }
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
        }
    }

    private struct LandmarkPreset {
        let nameEN: String
        let nameTC: String
        let icon: String
        let lat: Double
        let lon: Double
    }

    private static let popularLandmarks: [LandmarkPreset] = [
        LandmarkPreset(nameEN: "HK Airport", nameTC: "香港國際機場", icon: "airplane", lat: 22.3157, lon: 113.9364),
        LandmarkPreset(nameEN: "Central", nameTC: "中環", icon: "building.2.fill", lat: 22.2819, lon: 114.1583),
        LandmarkPreset(nameEN: "Mong Kok", nameTC: "旺角朗豪坊", icon: "bag.fill", lat: 22.3182, lon: 114.1686),
        LandmarkPreset(nameEN: "Causeway Bay", nameTC: "銅鑼灣時代廣場", icon: "sparkles", lat: 22.2783, lon: 114.1822),
        LandmarkPreset(nameEN: "Tsim Sha Tsui", nameTC: "尖沙咀海港城", icon: "ferry.fill", lat: 22.2951, lon: 114.1688),
        LandmarkPreset(nameEN: "Kai Tak", nameTC: "啟德體育園", icon: "sportscourt.fill", lat: 22.3220, lon: 114.1977)
    ]
}

private struct ItineraryCardView: View {
    let itinerary: TripItinerary
    var onSelectStop: (BusStop) -> Void
    var onInspectRoute: () -> Void
    var onStartNavigation: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let reason = itinerary.recommendationReason {
                Text(reason)
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                    .foregroundStyle(.tint)
            }

            // Header: total time, arrival clock time, fare, and Go button
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(
                            LocalizationHelper.text(
                                en: "\(itinerary.totalMinutes) min",
                                tc: "\(itinerary.totalMinutes) 分鐘"
                            )
                        )
                        .font(.title3.monospacedDigit().bold())

                        if let fare = itinerary.formattedTotalFare {
                            Text(fare)
                                .font(.caption.monospacedDigit().bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.14), in: Capsule())
                                .foregroundStyle(.tint)
                        }

                        let etaArrival = Date().addingTimeInterval(TimeInterval(itinerary.totalMinutes * 60))
                        Text(
                            LocalizationHelper.text(
                                en: "• \(etaArrival.formatted(date: .omitted, time: .shortened))",
                                tc: "• \(etaArrival.formatted(date: .omitted, time: .shortened)) 到"
                            )
                        )
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 6) {
                        Text(
                            itinerary.legs.isEmpty
                                ? LocalizationHelper.text(en: "Direct walk", tc: "直接步行")
                                : (itinerary.transferCount == 0
                                    ? LocalizationHelper.text(en: "Direct route", tc: "直達路線")
                                    : LocalizationHelper.text(
                                        en: "\(itinerary.transferCount) transfer(s)",
                                        tc: "轉乘 \(itinerary.transferCount) 次"
                                    ))
                        )
                        Text("• \(LocalizationHelper.text(en: "Walk", tc: "步行")) \(LocalizationHelper.formatDistance(itinerary.totalWalkMeters))")
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    onStartNavigation()
                } label: {
                    Label(
                        LocalizationHelper.text(en: "Go", tc: "導航"),
                        systemImage: "location.north.fill"
                    )
                    .font(.caption.bold())
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityLabel(
                    LocalizationHelper.text(
                        en: "Start navigation for \(itinerary.summaryChain), \(itinerary.totalMinutes) minutes",
                        tc: "開始導航：\(itinerary.summaryChain)，約 \(itinerary.totalMinutes) 分鐘"
                    )
                )
            }

            // Route chain pills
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

            Divider()

            // Step-by-step timeline preview
            VStack(alignment: .leading, spacing: 7) {
                if itinerary.legs.isEmpty {
                    Label(
                        LocalizationHelper.text(
                            en: "Walk \(LocalizationHelper.formatDistance(itinerary.initialWalkMeters)) (\(itinerary.initialWalkMinutes) min) to \(itinerary.destinationName)",
                            tc: "步行 \(LocalizationHelper.formatDistance(itinerary.initialWalkMeters)) (\(itinerary.initialWalkMinutes) 分鐘) 往 \(itinerary.destinationName)"
                        ),
                        systemImage: "figure.walk"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } else {
                    Label(
                        LocalizationHelper.text(
                            en: "Walk \(LocalizationHelper.formatDistance(itinerary.initialWalkMeters)) (\(itinerary.initialWalkMinutes) min) → \(itinerary.legs[0].boardingStop.localizedName)",
                            tc: "步行 \(LocalizationHelper.formatDistance(itinerary.initialWalkMeters)) (\(itinerary.initialWalkMinutes) 分鐘) → \(itinerary.legs[0].boardingStop.localizedName)"
                        ),
                        systemImage: "figure.walk"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    ForEach(Array(itinerary.legs.enumerated()), id: \.element.id) { idx, leg in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(leg.busOperator.pinColor)
                                    .frame(width: 8, height: 8)
                                Text("\(leg.busOperator.displayName) \(leg.displayRouteName)")
                                    .font(.caption.bold())
                                if let wait = leg.liveWaitMinutes {
                                    Text(
                                        LocalizationHelper.text(
                                            en: "• Next \(wait) min",
                                            tc: "• \(wait) 分鐘"
                                        )
                                    )
                                    .font(.caption2.bold())
                                    .foregroundStyle(.green)
                                }
                                Text("• \(leg.stopCount) \(LocalizationHelper.text(en: "stops", tc: "站")) (~\(leg.estimatedRideMinutes)m)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                if let legFare = leg.formattedFare {
                                    FareBadgePill(text: legFare)
                                }
                            }

                            if !leg.alternativeRoutes.isEmpty {
                                Text(
                                    idx == 0
                                        ? LocalizationHelper.text(
                                            en: "Also boardable: \(leg.alternativeRoutes.joined(separator: ", "))",
                                            tc: "亦可乘搭：\(leg.alternativeRoutes.joined(separator: "、"))"
                                        )
                                        : LocalizationHelper.text(
                                            en: "Or transfer to: \(leg.alternativeRoutes.joined(separator: ", "))",
                                            tc: "或轉乘：\(leg.alternativeRoutes.joined(separator: "、"))"
                                        )
                                )
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.tint)
                                .padding(.leading, 14)
                            }

                            HStack(spacing: 4) {
                                Button {
                                    onSelectStop(leg.boardingStop)
                                } label: {
                                    Text(leg.boardingStop.localizedName)
                                        .font(.caption2)
                                        .underline()
                                }
                                .buttonStyle(.plain)

                                Image(systemName: "arrow.right")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)

                                Button {
                                    onSelectStop(leg.alightingStop)
                                } label: {
                                    Text(leg.alightingStop.localizedName)
                                        .font(.caption2)
                                        .underline()
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.leading, 14)
                        }

                        if idx < itinerary.transferWalkMeters.count {
                            let walkM = itinerary.transferWalkMeters[idx]
                            let nextStopName = itinerary.legs[idx + 1].boardingStop.localizedName
                            Label(
                                LocalizationHelper.text(
                                    en: "Transfer \(LocalizationHelper.formatDistance(walkM)) → \(nextStopName)",
                                    tc: "轉乘步行 \(LocalizationHelper.formatDistance(walkM)) → \(nextStopName)"
                                ),
                                systemImage: "figure.walk"
                            )
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }

                    Label(
                        LocalizationHelper.text(
                            en: "Walk \(LocalizationHelper.formatDistance(itinerary.finalWalkMeters)) (\(itinerary.finalWalkMinutes) min) → \(itinerary.destinationName)",
                            tc: "步行 \(LocalizationHelper.formatDistance(itinerary.finalWalkMeters)) (\(itinerary.finalWalkMinutes) 分鐘) → \(itinerary.destinationName)"
                        ),
                        systemImage: "flag.checkered"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .transitCard()
        .contentShape(Rectangle())
        .onTapGesture {
            onInspectRoute()
        }
    }
}
