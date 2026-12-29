import CoreLocation
import HKBusCore
import MapKit
import SwiftUI

/// Adaptive V2 root view:
/// - macOS: `NavigationSplitView` with Times/Trip sidebar + full-bleed MapKit canvas + map style switcher + floating glass inspector.
/// - iOS: Full-screen MapKit canvas + floating glass top bar (`Times`, `Trip`, `Weather`, `中/EN`, `Map Style`) + multi-detent sheets.
struct ContentView: View {
    @ObservedObject var viewModel: BusMapViewModel
    @ObservedObject var locationManager: LocationManager
    @ObservedObject var favoritesService: FavoritesService
    @ObservedObject private var networkMonitor = NetworkMonitor.shared
    @ObservedObject private var navigationManager = TripNavigationManager.shared
    @ObservedObject private var languageSettings = LanguageSettings.shared
    @ObservedObject private var launchBridge = CommuteLaunchBridge.shared

    @State private var cameraPosition: MapCameraPosition = .region(BusMapViewModel.hongKongDefaultRegion)
    @State private var bestCenteredAccuracy: CLLocationAccuracy = .greatestFiniteMagnitude
    @State private var activeSheetMode: SearchAndNearbyView.Mode?
    @State private var mapStyleOption: TransitMapStyleOption = .standard
    #if os(macOS)
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    #endif

    var body: some View {
        Group {
            #if os(macOS)
            macOSLayout
            #else
            iOSLayout
            #endif
        }
        .onChange(of: locationManager.userLocation) { _, newLocation in
            guard let location = newLocation, location.horizontalAccuracy >= 0 else { return }
            navigationManager.updateLocation(location)
            let isFirstFix = bestCenteredAccuracy == .greatestFiniteMagnitude
            let isMuchMoreAccurate = bestCenteredAccuracy > 150 && location.horizontalAccuracy < bestCenteredAccuracy * 0.5
            guard isFirstFix || isMuchMoreAccurate else { return }
            bestCenteredAccuracy = location.horizontalAccuracy
            centerMap(on: location.coordinate, spanDelta: 0.012)
        }
        .onChange(of: viewModel.selectedRouteStops) { _, stops in
            if let closest = viewModel.closestRouteStop(to: locationManager.userLocation)?.stop {
                centerMap(on: closest.coordinate, spanDelta: 0.02)
            } else if let first = stops.first {
                centerMap(on: first.coordinate, spanDelta: 0.04)
            }
        }
        .onChange(of: launchBridge.pendingAction) { _, action in
            handleExternalAction(action)
        }
        .onChange(of: viewModel.allStops.count) { _, _ in
            // Retry cold-launch deep link (`hkbus://stop/...`) once offline seed stops finish loading
            if case .openStop = launchBridge.pendingAction {
                handleExternalAction(launchBridge.pendingAction)
            }
        }
        .onChange(of: navigationManager.isNavigating) { _, isNavigating in
            locationManager.setNavigationMode(isNavigating)
        }
        .onOpenURL { url in
            _ = launchBridge.handleDeepLink(url)
        }
    }

    private func handleExternalAction(_ action: PendingLaunchAction?) {
        guard let action else { return }
        switch action {
        case .openStop(let stopId):
            if let stop = viewModel.resolveStop(byId: stopId) {
                selectAndFocus(stop)
                _ = launchBridge.consume()
            }
        case .commuteHome, .commuteWork:
            #if os(iOS)
            activeSheetMode = .trip
            #elseif os(macOS)
            columnVisibility = .all
            NSApp.activate(ignoringOtherApps: true)
            #endif
        }
    }

    // MARK: - macOS Layout

    #if os(macOS)
    private var macOSLayout: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SearchAndNearbyView(
                viewModel: viewModel,
                locationManager: locationManager,
                favoritesService: favoritesService,
                onSelectStop: { stop in
                    viewModel.clearSelectedRoute()
                    selectAndFocus(stop)
                },
                onSelectRoute: { route in
                    viewModel.clearSelection()
                    viewModel.selectRoute(route)
                },
                onStartNavigation: { itinerary, alertStops in
                    startTripNavigation(itinerary, alertStops: alertStops)
                }
            )
            .navigationTitle(LocalizationHelper.text(en: "HK Bus Tracker", tc: "香港交通實時導航"))
            .navigationSplitViewColumnWidth(min: 310, ideal: 365, max: 450)
        } detail: {
            ZStack(alignment: .trailing) {
                BusMapView(
                    viewModel: viewModel,
                    locationManager: locationManager,
                    cameraPosition: $cameraPosition,
                    mapStyleOption: mapStyleOption
                )

                if let selected = viewModel.selectedStop {
                    StopETASheetView(
                        stop: selected,
                        viewModel: viewModel,
                        favoritesService: favoritesService,
                        onSelectRoute: { route in
                            viewModel.clearSelection()
                            viewModel.selectRoute(route)
                        },
                        onClose: {
                            viewModel.clearSelection()
                        }
                    )
                    .frame(width: 420)
                    .frame(maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.24), radius: 14, x: -2, y: 4)
                    .padding(14)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                } else if let route = viewModel.selectedRoute {
                    RouteDetailSheetView(
                        route: route,
                        viewModel: viewModel,
                        locationManager: locationManager,
                        onSelectStop: { stop in
                            viewModel.clearSelectedRoute()
                            selectAndFocus(stop)
                        },
                        onClose: {
                            viewModel.clearSelectedRoute()
                        }
                    )
                    .frame(width: 420)
                    .frame(maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.24), radius: 14, x: -2, y: 4)
                    .padding(14)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .overlay(alignment: .topLeading) {
                statusBanner
            }
            .overlay(alignment: .bottomLeading) {
                floatingMapToolbar
                    .padding(.leading, 14)
                    .padding(.bottom, 28)
            }
        }
    }
    #endif

    // MARK: - iOS Layout

    #if os(iOS)
    private var iOSLayout: some View {
        ZStack(alignment: .top) {
            BusMapView(
                viewModel: viewModel,
                locationManager: locationManager,
                cameraPosition: $cameraPosition,
                mapStyleOption: mapStyleOption
            )
            .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        activeSheetMode = .times
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "clock.fill")
                                .foregroundStyle(.tint)
                            Text(LocalizationHelper.text(en: "Times", tc: "班次查詢"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer(minLength: 2)
                            if viewModel.isLoadingStops {
                                ProgressView()
                                    .controlSize(.small)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 11)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizationHelper.text(en: "Open times and stops", tc: "開啟班次及車站"))

                    Button {
                        activeSheetMode = .trip
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                            Text(LocalizationHelper.text(en: "Trip", tc: "路線規劃"))
                                .font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.16), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizationHelper.text(en: "Open trip planner", tc: "開啟路線規劃"))

                    Button {
                        languageSettings.toggle()
                        Task { await viewModel.refreshCurrentStopETAs() }
                    } label: {
                        Text(LocalizationHelper.isTraditionalChinese ? "EN" : "中")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 11)
                            .padding(.vertical, 11)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(.primary)
                            .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizationHelper.text(en: "Switch language to Traditional Chinese", tc: "切換語言為英文"))
                }
                .padding(.horizontal, 12)

                HStack(spacing: 8) {
                    floatingMapToolbar
                    Spacer(minLength: 4)
                    TrafficAlertPillView()
                    HKWeatherPillView(userLocation: locationManager.userLocation, fullWidthBanner: false)
                }
                .padding(.horizontal, 12)

                statusBanner
            }
            .padding(.top, 8)
        }
        .sheet(item: $activeSheetMode) { mode in
            NavigationStack {
                SearchAndNearbyView(
                    viewModel: viewModel,
                    locationManager: locationManager,
                    favoritesService: favoritesService,
                    initialMode: mode,
                    onSelectStop: { stop in
                        activeSheetMode = nil
                        selectAndFocus(stop)
                    },
                    onSelectRoute: { route in
                        activeSheetMode = nil
                        viewModel.selectRoute(route)
                    },
                    onStartNavigation: { itinerary, alertStops in
                        activeSheetMode = nil
                        startTripNavigation(itinerary, alertStops: alertStops)
                    }
                )
                .navigationTitle(
                    mode == .times
                        ? LocalizationHelper.text(en: "Times & Stops", tc: "班次及車站")
                        : LocalizationHelper.text(en: "Trip Planner", tc: "路線規劃")
                )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(LocalizationHelper.text(en: "Done", tc: "完成")) {
                            activeSheetMode = nil
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $viewModel.selectedRoute, onDismiss: {
            viewModel.clearSelectedRoute()
        }) { route in
            RouteDetailSheetView(
                route: route,
                viewModel: viewModel,
                locationManager: locationManager,
                onSelectStop: { stop in
                    viewModel.clearSelectedRoute()
                    selectAndFocus(stop)
                },
                onClose: {
                    viewModel.clearSelectedRoute()
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $viewModel.selectedStop, onDismiss: {
            viewModel.clearSelection()
        }) { stop in
            StopETASheetView(
                stop: stop,
                viewModel: viewModel,
                favoritesService: favoritesService,
                onSelectRoute: { route in
                    viewModel.clearSelection()
                    viewModel.selectRoute(route)
                },
                onClose: {
                    viewModel.clearSelection()
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
    #endif

    // MARK: - Floating Overlays

    private var floatingMapToolbar: some View {
        HStack(spacing: 4) {
            ForEach(TransitMapStyleOption.allCases) { opt in
                let selected = mapStyleOption == opt
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        mapStyleOption = opt
                    }
                } label: {
                    Label(opt.title, systemImage: opt.icon)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            selected ? Color.accentColor : Color.clear,
                            in: Capsule()
                        )
                        .foregroundStyle(selected ? .white : .primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LocalizationHelper.text(en: "Map style: \(opt.title)", tc: "地圖樣式：\(opt.title)"))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
    }

    @ViewBuilder
    private var statusBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            if navigationManager.isNavigating {
                TripNavigationBannerView(locationManager: locationManager)
                    .frame(maxWidth: 430)
            }
            if !networkMonitor.isConnected {
                Label(
                    LocalizationHelper.text(
                        en: "Offline — showing cached stops & schedules",
                        tc: "離線模式 — 顯示已快取車站及路線"
                    ),
                    systemImage: "wifi.slash"
                )
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.orange.opacity(0.92), in: Capsule())
                .foregroundStyle(.white)
                .accessibilityLabel(LocalizationHelper.text(en: "Offline mode, showing cached stops and schedules", tc: "離線模式，顯示已快取車站及路線"))
            }
            if let err = viewModel.stopLoadError {
                Text(err)
                    .font(.caption)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.red.opacity(0.9), in: Capsule())
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
    }

    private func selectAndFocus(_ stop: BusStop) {
        viewModel.selectStop(stop)
        centerMap(on: stop.coordinate, spanDelta: 0.008)
    }

    private func startTripNavigation(_ itinerary: TripItinerary, alertStops: Int = 1) {
        viewModel.clearSelection()
        viewModel.clearSelectedRoute()
        navigationManager.startNavigation(
            itinerary: itinerary,
            currentLocation: locationManager.userLocation,
            alertStopsBeforeAlighting: alertStops
        )
        Task { await TripPlannerService.shared.enrichRoadGeometry(for: itinerary) }
        let target = itinerary.legs.first?.boardingStop.coordinate ?? itinerary.originCoordinate
        centerMap(on: target, spanDelta: 0.015)
    }

    private func centerMap(on coordinate: CLLocationCoordinate2D, spanDelta: CLLocationDegrees) {
        withAnimation(.easeInOut(duration: 0.35)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(latitudeDelta: spanDelta, longitudeDelta: spanDelta)
                )
            )
        }
    }
}
