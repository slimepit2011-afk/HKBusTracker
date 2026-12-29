import HKBusCore
import SwiftUI

@main
struct HKBusTrackerApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var viewModel = BusMapViewModel()
    @StateObject private var locationManager = LocationManager()
    @StateObject private var favoritesService = FavoritesService()
    @StateObject private var liveActivityManager = LiveActivityManager.shared
    @StateObject private var weatherService = WeatherService.shared
    @StateObject private var trafficAlertService = TrafficAlertService.shared

    init() {
        BackgroundRefreshManager.shared.register()
    }

    var body: some Scene {
        WindowGroup("HK Bus Tracker", id: "main") {
            ContentView(
                viewModel: viewModel,
                locationManager: locationManager,
                favoritesService: favoritesService
            )
            .task {
                locationManager.requestPermissionAndStart()
                weatherService.startMonitoring()
                trafficAlertService.startMonitoring()
                await viewModel.loadStops()
                await viewModel.refreshWidgetFavoriteETAs(favoriteIDs: favoritesService.favoriteIDs)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    Task {
                        await viewModel.refreshWidgetFavoriteETAs(favoriteIDs: favoritesService.favoriteIDs)
                    }
                    if liveActivityManager.trackedBus != nil || TripNavigationManager.shared.isNavigating {
                        BackgroundRefreshManager.shared.scheduleNextRefresh(afterSeconds: 60)
                    }
                }
            }
        }
        #if os(macOS)
        .defaultSize(width: 1260, height: 800)
        #endif

        #if os(macOS)
        MenuBarExtra {
            MenuBarCountdownView(
                liveActivityManager: liveActivityManager,
                weatherService: weatherService
            )
        } label: {
            // Plain static Label driven by a 15s background ticker — NEVER put TimelineView inside MenuBarExtra label,
            // as macOS SwiftUI MenuBarExtraHost will spin at 100% CPU.
            Label(
                liveActivityManager.menuBarTitle,
                systemImage: liveActivityManager.trackedBus != nil ? "bus.doubledecker.fill" : "bus"
            )
        }
        .menuBarExtraStyle(.window)
        #endif
    }
}

#if os(macOS)
private struct MenuBarCountdownView: View {
    @ObservedObject var liveActivityManager: LiveActivityManager
    @ObservedObject var weatherService: WeatherService
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("HK Bus Tracker", systemImage: "bus.doubledecker.fill")
                    .font(.subheadline.bold())
                Spacer()
                if let snap = weatherService.snapshot {
                    HStack(spacing: 4) {
                        Image(systemName: snap.symbolName)
                            .foregroundStyle(snap.symbolColor)
                        Text(snap.formattedTemperature)
                            .monospacedDigit()
                        ForEach(snap.activeWarnings.prefix(3)) { warn in
                            HKOWarningIconTile(warning: warn, size: 14)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }

            Divider()

            if let tracked = liveActivityManager.trackedBus {
                HStack(spacing: 10) {
                    RouteCodePlate(
                        busOperator: tracked.busOperator,
                        routeCode: tracked.route,
                        large: true
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("→ \(tracked.destination)")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(tracked.stopName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let secs = max(0, Int(tracked.etaDate.timeIntervalSince(context.date)))
                        let mins = secs / 60
                        let rem = secs % 60
                        Text(secs == 0 ? LocalizationHelper.text(en: "Arriving", tc: "即將到達") : String(format: "%d:%02d", mins, rem))
                            .font(.title3.monospacedDigit().bold())
                            .foregroundStyle(mins <= 1 ? .green : .primary)
                    }
                }
                .padding(10)
                .transitCard(highlighted: true, accent: tracked.busOperator.pinColor)

                HStack {
                    Button {
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                    } label: {
                        Label(LocalizationHelper.text(en: "Open App", tc: "開啟主視窗"), systemImage: "macwindow")
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button(role: .destructive) {
                        liveActivityManager.stopTracking()
                    } label: {
                        Label(LocalizationHelper.text(en: "Unpin", tc: "取消釘選"), systemImage: "stop.circle")
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(
                        LocalizationHelper.text(
                            en: "Tap the timer icon (⏱) on any bus, minibus, MTR, or Light Rail departure to pin a live second-by-second countdown here.",
                            tc: "點擊任何巴士、小巴、港鐵或輕鐵班次的計時圖示 (⏱)，即可在此顯示實時秒數倒數。"
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Button {
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                    } label: {
                        Label(LocalizationHelper.text(en: "Open HK Bus Tracker", tc: "開啟 HK Bus Tracker"), systemImage: "macwindow")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(14)
        .frame(width: 315)
    }
}
#endif
