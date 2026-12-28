import Foundation

/// Action dispatched by Siri App Intents, Action Button, or Widget deep links (`hkbus://...`).
public enum PendingLaunchAction: Equatable, Sendable {
    case commuteHome
    case commuteWork
    case openStop(String)
}

/// Bridges external launches (Siri Shortcuts, iPhone Action Button, Widgets) into `ContentView`.
@MainActor
public final class CommuteLaunchBridge: ObservableObject {
    public static let shared = CommuteLaunchBridge()

    @Published public var pendingAction: PendingLaunchAction?

    public init() {}

    public func trigger(_ action: PendingLaunchAction) {
        pendingAction = action
    }

    public func handleDeepLink(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "hkbus" else { return false }
        let host = url.host?.lowercased() ?? ""
        let pathComponent = url.pathComponents.dropFirst().first ?? ""

        switch host {
        case "commute":
            if pathComponent.lowercased() == "home" {
                pendingAction = .commuteHome
                return true
            } else if pathComponent.lowercased() == "work" {
                pendingAction = .commuteWork
                return true
            }
        case "stop":
            if let decoded = pathComponent.removingPercentEncoding, !decoded.isEmpty {
                pendingAction = .openStop(decoded)
                return true
            }
        default:
            break
        }
        return false
    }

    public func consume() -> PendingLaunchAction? {
        defer { pendingAction = nil }
        return pendingAction
    }
}
