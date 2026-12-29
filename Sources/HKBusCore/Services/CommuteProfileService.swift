import CoreLocation
import Foundation

/// A user-saved or recently visited destination in Hong Kong (Home, Work/School, or Recent).
public struct SavedCommutePlace: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var subtitle: String
    public var latitude: Double
    public var longitude: Double
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        subtitle: String = "",
        latitude: Double,
        longitude: Double,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.latitude = latitude
        self.longitude = longitude
        self.updatedAt = updatedAt
    }

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// Persists 1-tap Home, Work/School, and Recent Trip Destinations in `UserDefaults`.
@MainActor
public final class CommuteProfileService: ObservableObject {
    public static let shared = CommuteProfileService()

    @Published public private(set) var homePlace: SavedCommutePlace?
    @Published public private(set) var workPlace: SavedCommutePlace?
    @Published public private(set) var recentPlaces: [SavedCommutePlace] = []

    private let defaults: UserDefaults
    private let homeKey = "hkbus.commute.home"
    private let workKey = "hkbus.commute.work"
    private let recentsKey = "hkbus.commute.recents"

    public init(defaults: UserDefaults? = nil) {
        let resolved = defaults ?? SharedWidgetStore.sharedDefaults
        self.defaults = resolved
        if defaults == nil {
            SharedWidgetStore.migrateFromStandardIfNeeded(keys: [homeKey, workKey, recentsKey], to: resolved)
        }
        let decoder = JSONDecoder()
        if let data = resolved.data(forKey: homeKey),
           let decoded = try? decoder.decode(SavedCommutePlace.self, from: data) {
            self.homePlace = decoded
        }
        if let data = resolved.data(forKey: workKey),
           let decoded = try? decoder.decode(SavedCommutePlace.self, from: data) {
            self.workPlace = decoded
        }
        if let data = resolved.data(forKey: recentsKey),
           let decoded = try? decoder.decode([SavedCommutePlace].self, from: data) {
            self.recentPlaces = decoded
        }
    }

    public func setHome(name: String, subtitle: String = "", coordinate: CLLocationCoordinate2D) {
        let place = SavedCommutePlace(
            id: "HOME",
            name: name,
            subtitle: subtitle,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
        homePlace = place
        save(place, forKey: homeKey)
        SharedWidgetStore.shared.updateCommutePlaces(homeName: place.name, workName: workPlace?.name)
    }

    public func clearHome() {
        homePlace = nil
        defaults.removeObject(forKey: homeKey)
        SharedWidgetStore.shared.updateCommutePlaces(homeName: nil, workName: workPlace?.name)
    }

    public func setWork(name: String, subtitle: String = "", coordinate: CLLocationCoordinate2D) {
        let place = SavedCommutePlace(
            id: "WORK",
            name: name,
            subtitle: subtitle,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
        workPlace = place
        save(place, forKey: workKey)
        SharedWidgetStore.shared.updateCommutePlaces(homeName: homePlace?.name, workName: place.name)
    }

    public func clearWork() {
        workPlace = nil
        defaults.removeObject(forKey: workKey)
        SharedWidgetStore.shared.updateCommutePlaces(homeName: homePlace?.name, workName: nil)
    }

    public func recordRecent(name: String, subtitle: String = "", coordinate: CLLocationCoordinate2D) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        var updated = recentPlaces.filter { existing in
            existing.name.caseInsensitiveCompare(trimmed) != .orderedSame
        }
        updated.insert(
            SavedCommutePlace(
                name: trimmed,
                subtitle: subtitle,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            ),
            at: 0
        )
        if updated.count > 8 {
            updated = Array(updated.prefix(8))
        }
        recentPlaces = updated
        if let data = try? JSONEncoder().encode(updated) {
            defaults.set(data, forKey: recentsKey)
        }
    }

    public func clearRecents() {
        recentPlaces = []
        defaults.removeObject(forKey: recentsKey)
    }

    private func save<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}
