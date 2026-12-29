import Foundation

/// Persists favorite bus stop composite IDs and pinned route keys in `UserDefaults`.
@MainActor
public final class FavoritesService: ObservableObject {
    @Published public private(set) var favoriteIDs: Set<String>
    @Published public private(set) var pinnedRouteKeys: Set<String>

    private let defaults: UserDefaults
    private let storageKey = "hkbus.favoriteStopIDs"
    private let pinnedRoutesKey = "hkbus.pinnedRouteKeys"

    public init(defaults: UserDefaults? = nil) {
        let resolved = defaults ?? SharedWidgetStore.sharedDefaults
        self.defaults = resolved
        if defaults == nil {
            SharedWidgetStore.migrateFromStandardIfNeeded(keys: [storageKey, pinnedRoutesKey], to: resolved)
        }
        let saved = resolved.stringArray(forKey: storageKey) ?? []
        self.favoriteIDs = Set(saved)
        let savedRoutes = resolved.stringArray(forKey: pinnedRoutesKey) ?? []
        self.pinnedRouteKeys = Set(savedRoutes)
    }

    public func isFavorite(_ stop: BusStop) -> Bool {
        favoriteIDs.contains(stop.id)
    }

    public func toggle(_ stop: BusStop) {
        if favoriteIDs.contains(stop.id) {
            favoriteIDs.remove(stop.id)
        } else {
            favoriteIDs.insert(stop.id)
        }
        defaults.set(Array(favoriteIDs).sorted(), forKey: storageKey)
    }

    public static func routePinKey(for eta: BusETA) -> String {
        "\(eta.busOperator.rawValue):\(eta.route)"
    }

    public func isRoutePinned(_ eta: BusETA) -> Bool {
        pinnedRouteKeys.contains(Self.routePinKey(for: eta))
    }

    public func togglePinnedRoute(_ eta: BusETA) {
        let key = Self.routePinKey(for: eta)
        if pinnedRouteKeys.contains(key) {
            pinnedRouteKeys.remove(key)
        } else {
            pinnedRouteKeys.insert(key)
        }
        defaults.set(Array(pinnedRouteKeys).sorted(), forKey: pinnedRoutesKey)
    }
}
