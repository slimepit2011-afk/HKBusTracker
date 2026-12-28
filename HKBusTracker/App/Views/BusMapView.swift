import HKBusCore
import MapKit
import SwiftUI

/// Multiplatform MapKit view displaying all 5 Hong Kong transit modes (KMB, Citybus, GMB, MTR, Light Rail),
/// multi-leg trip polylines, real `MKDirections` walking footpaths, and interactive map style controls.
struct BusMapView: View {
    @ObservedObject var viewModel: BusMapViewModel
    @ObservedObject var locationManager: LocationManager
    @ObservedObject private var navigationManager = TripNavigationManager.shared
    @ObservedObject private var tripPlanner = TripPlannerService.shared
    @Binding var cameraPosition: MapCameraPosition
    var mapStyleOption: TransitMapStyleOption = .standard

    private var resolvedMapStyle: MapStyle {
        switch mapStyleOption {
        case .standard:
            return .standard(elevation: .realistic, pointsOfInterest: .excludingAll)
        case .hybrid:
            return .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll)
        }
    }

    var body: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()

            if let itinerary = navigationManager.activeItinerary ?? tripPlanner.previewedItinerary {
                // Multi-leg transit polylines & boarding/alighting markers (road-snapped when available)
                ForEach(itinerary.legs) { leg in
                    let legCoords = !leg.roadPolyline.isEmpty
                        ? leg.roadPolyline.map(\.coordinate)
                        : leg.stopCoordinates.map(\.coordinate)
                    if legCoords.count >= 2 {
                        let lineColor = leg.busOperator == .mtr
                            ? MTRStationDirectory.lineColor(leg.routeCode)
                            : leg.busOperator.pinColor
                        MapPolyline(coordinates: legCoords)
                            .stroke(lineColor, style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
                    }
                    Annotation(
                        LocalizationHelper.text(en: "Board \(leg.routeCode)", tc: "上車 \(leg.routeCode)"),
                        coordinate: leg.boardingStop.coordinate
                    ) {
                        ZStack {
                            Circle()
                                .fill(leg.busOperator.pinColor)
                                .frame(width: 26, height: 26)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                                .shadow(radius: 3)
                            Image(systemName: "arrow.up")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(leg.busOperator.badgeTextColor)
                        }
                    }
                    Annotation(
                        LocalizationHelper.text(en: "Drop off", tc: "落車"),
                        coordinate: leg.alightingStop.coordinate
                    ) {
                        ZStack {
                            Circle()
                                .fill(leg.busOperator.pinColor)
                                .frame(width: 26, height: 26)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                                .shadow(radius: 3)
                            Image(systemName: "arrow.down")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(leg.busOperator.badgeTextColor)
                        }
                    }
                }

                // Dashed walking polylines following actual MKDirections street footpaths
                if !itinerary.initialWalkPath.isEmpty {
                    MapPolyline(coordinates: itinerary.initialWalkPath.map(\.coordinate))
                        .stroke(.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [6, 5]))
                } else if let firstBoard = itinerary.legs.first?.boardingStop.coordinate {
                    MapPolyline(coordinates: [itinerary.originCoordinate, firstBoard])
                        .stroke(.cyan, style: StrokeStyle(lineWidth: 3.5, dash: [6, 5]))
                } else {
                    MapPolyline(coordinates: [itinerary.originCoordinate, itinerary.destinationCoordinate])
                        .stroke(.cyan, style: StrokeStyle(lineWidth: 4, dash: [6, 5]))
                }

                if !itinerary.finalWalkPath.isEmpty {
                    MapPolyline(coordinates: itinerary.finalWalkPath.map(\.coordinate))
                        .stroke(.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [6, 5]))
                } else if let lastAlight = itinerary.legs.last?.alightingStop.coordinate {
                    MapPolyline(coordinates: [lastAlight, itinerary.destinationCoordinate])
                        .stroke(.cyan, style: StrokeStyle(lineWidth: 3.5, dash: [6, 5]))
                }

                if itinerary.legs.count > 1 {
                    ForEach(0..<(itinerary.legs.count - 1), id: \.self) { idx in
                        if idx < itinerary.transferWalkPaths.count, !itinerary.transferWalkPaths[idx].isEmpty {
                            MapPolyline(coordinates: itinerary.transferWalkPaths[idx].map(\.coordinate))
                                .stroke(.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [6, 5]))
                        } else {
                            let fromCoord = itinerary.legs[idx].alightingStop.coordinate
                            let toCoord = itinerary.legs[idx + 1].boardingStop.coordinate
                            MapPolyline(coordinates: [fromCoord, toCoord])
                                .stroke(.cyan, style: StrokeStyle(lineWidth: 3.5, dash: [6, 5]))
                        }
                    }
                }

                Annotation(itinerary.destinationName, coordinate: itinerary.destinationCoordinate) {
                    Image(systemName: "flag.checkered.circle.fill")
                        .font(.title)
                        .foregroundStyle(.red)
                        .background(Circle().fill(.white))
                        .shadow(radius: 4)
                }
            } else if let route = viewModel.selectedRoute {
                let routeCoords = viewModel.selectedRoutePolyline.count >= 2
                    ? viewModel.selectedRoutePolyline.map(\.coordinate)
                    : viewModel.selectedRouteStops.map(\.coordinate)
                if routeCoords.count >= 2 {
                    MapPolyline(coordinates: routeCoords)
                        .stroke(route.busOperator.pinColor, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
                }
            }

            // Zoomed-out stop clusters (tap to zoom in cleanly)
            ForEach(viewModel.visibleClusters) { cluster in
                Annotation("\(cluster.count)", coordinate: cluster.coordinate, anchor: .center) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            cameraPosition = .region(cluster.boundingRegion)
                        }
                    } label: {
                        ClusterBadgeView(cluster: cluster)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        LocalizationHelper.text(
                            en: "\(cluster.count) transit stops",
                            tc: "\(cluster.count) 個車站"
                        )
                    )
                }
            }

            ForEach(viewModel.visibleStops) { stop in
                let isSelected = viewModel.selectedStop?.id == stop.id
                Annotation(
                    stop.localizedName,
                    coordinate: stop.coordinate,
                    anchor: .bottom
                ) {
                    Button {
                        withAnimation(.snappy(duration: 0.24)) {
                            viewModel.selectStop(stop)
                        }
                    } label: {
                        StopPinView(stop: stop, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(stop.operators.map(\.displayName).joined(separator: " & ")) \(stop.localizedName)")
                }
            }
        }
        .mapStyle(resolvedMapStyle)
        .mapControls {
            MapUserLocationButton()
            MapCompass()
            #if os(macOS)
            MapZoomStepper()
            MapScaleView()
            #endif
        }
        .onMapCameraChange(frequency: .continuous) { context in
            viewModel.onRegionChanged(context.region)
        }
    }
}

/// Custom tactile pin badge colored by operator (split crimson/amber for combined KMB + Citybus stops,
/// distinct icons for Double-Decker, Minibus, MTR Heavy Rail, and Light Rail).
private struct StopPinView: View {
    let stop: BusStop
    let isSelected: Bool

    private var isRailHub: Bool {
        stop.busOperator == .mtr || stop.busOperator == .lrt
    }

    var body: some View {
        let baseSize: CGFloat = isRailHub ? 27 : 24
        let size: CGFloat = isSelected ? 36 : baseSize

        VStack(spacing: 0) {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(stop.busOperator.pinColor.opacity(0.28))
                        .frame(width: size + 10, height: size + 10)
                }

                if stop.isCombinedBusStop {
                    HStack(spacing: 0) {
                        BusOperator.kmb.pinColor
                        BusOperator.citybus.pinColor
                    }
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.32), radius: isSelected ? 6 : 2.5, y: 2)
                } else {
                    Circle()
                        .fill(stop.busOperator.pinColor)
                        .frame(width: size, height: size)
                        .shadow(color: .black.opacity(0.32), radius: isSelected ? 6 : 2.5, y: 2)
                }

                Image(systemName: stop.busOperator.symbolName)
                    .font(.system(size: isSelected ? 15 : (isRailHub ? 12 : 11), weight: .semibold))
                    .foregroundStyle(stop.isCombinedBusStop ? .white : stop.busOperator.badgeTextColor)
            }
            .overlay(
                Circle()
                    .stroke(.white, lineWidth: isSelected ? 2.5 : 1.6)
                    .frame(width: size, height: size)
            )

            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: isSelected ? 9 : 6))
                .foregroundStyle(stop.busOperator.pinColor)
                .offset(y: -2)
        }
        .scaleEffect(isSelected ? 1.1 : 1.0)
        .animation(.spring(response: 0.26, dampingFraction: 0.72), value: isSelected)
    }
}

/// Sleek count badge rendered when nearby transit stops cluster together while zoomed out.
private struct ClusterBadgeView: View {
    let cluster: MapStopCluster

    var body: some View {
        let diameter: CGFloat = cluster.count >= 50 ? 40 : (cluster.count >= 15 ? 35 : 30)
        ZStack {
            Circle()
                .fill(cluster.dominantOperator.pinColor.opacity(0.24))
                .frame(width: diameter + 8, height: diameter + 8)
            Circle()
                .fill(cluster.dominantOperator.pinColor)
                .frame(width: diameter, height: diameter)
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .shadow(color: .black.opacity(0.28), radius: 3, y: 1.5)
            Text("\(cluster.count)")
                .font(.system(size: cluster.count >= 100 ? 11 : 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(cluster.dominantOperator.badgeTextColor)
        }
    }
}
