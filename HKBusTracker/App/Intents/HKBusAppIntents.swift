#if canImport(AppIntents)
import AppIntents
import Foundation
import HKBusCore

enum CommuteTargetAppEnum: String, AppEnum {
    case home
    case work

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Commute Destination"
    static var caseDisplayRepresentations: [CommuteTargetAppEnum: DisplayRepresentation] = [
        .home: "Home",
        .work: "Work / School"
    ]
}

/// Siri / Action Button Intent: "When is the next bus home?"
struct NextBusHomeIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Bus Home"
    static var description = IntentDescription("Checks the live arrival time of your next pinned or favorite bus.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let snapshot = SharedWidgetStore.shared.loadSnapshot()
        // Prefer user's explicitly pinned live route if still upcoming
        if let pinned = snapshot.pinnedETAs.first, pinned.etaDate > Date().addingTimeInterval(-60) {
            let mins = max(0, Int(floor(pinned.etaDate.timeIntervalSinceNow / 60.0)))
            let backup = pinned.secondaryETADates.first.map {
                " Next in \(max(0, Int(floor($0.timeIntervalSinceNow / 60.0)))) min."
            } ?? ""
            return .result(dialog: "Next pinned \(pinned.busOperator.displayName) \(pinned.route) to \(pinned.localizedDestination) from \(pinned.localizedStopName) arrives in \(mins) min.\(backup)")
        }

        if let favStop = snapshot.favoriteStops.first,
           let live = try? await BusAPIService.shared.fetchETAs(for: favStop),
           let first = live.first(where: { $0.etaDate != nil }),
           let mins = first.minutesRemaining() {
            let backup = live.dropFirst().first(where: { $0.busOperator == first.busOperator && $0.route == first.route && $0.etaDate != nil })?.minutesRemaining()
            let backupText = backup.map { " Next in \($0) min." } ?? ""
            return .result(dialog: "Next \(first.busOperator.displayName) \(first.route) to \(first.localizedDestination) from \(favStop.localizedName) arrives in \(mins) min.\(backupText)")
        }

        return .result(dialog: "Open HK Bus Tracker and favorite a stop or pin a route first.")
    }
}

/// Siri / Action Button Intent: "Start commute to school / home" — opens the app straight into 1-tap Trip Planner & `導航`.
struct StartCommuteIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Commute"
    static var description = IntentDescription("Opens HK Bus Tracker and immediately plans your commute to Home or Work/School.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Destination", default: .home)
    var destination: CommuteTargetAppEnum

    @MainActor
    func perform() async throws -> some IntentResult {
        switch destination {
        case .home:
            CommuteLaunchBridge.shared.trigger(.commuteHome)
        case .work:
            CommuteLaunchBridge.shared.trigger(.commuteWork)
        }
        return .result()
    }
}

/// Siri / Spotlight Intent: Checks live ETAs at the user's top favorite stop.
struct CheckFavoriteStopETAIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Favorite Stop ETAs"
    static var description = IntentDescription("Shows upcoming live arrivals for your top favorite HK transit stop.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let snapshot = SharedWidgetStore.shared.loadSnapshot()
        guard let favStop = snapshot.favoriteStops.first else {
            return .result(dialog: "You haven't favorited a stop yet. Tap the heart icon on any stop in HK Bus Tracker.")
        }
        guard let etas = try? await BusAPIService.shared.fetchETAs(for: favStop), !etas.isEmpty else {
            return .result(dialog: "No live departures right now at \(favStop.localizedName).")
        }
        let summary = etas.prefix(3).compactMap { eta -> String? in
            guard let mins = eta.minutesRemaining() else { return nil }
            return "\(eta.route) in \(mins)m"
        }.joined(separator: ", ")
        return .result(dialog: "\(favStop.localizedName): \(summary)")
    }
}

struct HKBusShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NextBusHomeIntent(),
            phrases: [
                "Next bus home in \(.applicationName)",
                "When is my next bus in \(.applicationName)"
            ],
            shortTitle: "Next Bus Home",
            systemImageName: "bus.doubledecker.fill"
        )
        AppShortcut(
            intent: StartCommuteIntent(),
            phrases: [
                "Start commute in \(.applicationName)",
                "Go home with \(.applicationName)",
                "Start commute to \(\.$destination) in \(.applicationName)"
            ],
            shortTitle: "Start Commute",
            systemImageName: "location.north.fill"
        )
        AppShortcut(
            intent: CheckFavoriteStopETAIntent(),
            phrases: [
                "Check favorite stop in \(.applicationName)",
                "Check next arrivals in \(.applicationName)"
            ],
            shortTitle: "Favorite Stop ETAs",
            systemImageName: "clock.fill"
        )
    }
}
#endif
