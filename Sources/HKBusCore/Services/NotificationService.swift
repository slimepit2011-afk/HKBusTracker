import Foundation
import UserNotifications

/// Schedules local arrival reminders for selected bus/minibus/MTR departures.
@MainActor
public final class NotificationService: ObservableObject {
    public static let shared = NotificationService()

    @Published public private(set) var scheduledETAIDs: Set<String> = []
    @Published public private(set) var lastScheduledMessage: String?

    private let defaults = UserDefaults.standard
    private let storageKey = "hkbus.scheduledReminderIDs"

    public init() {
        let saved = defaults.stringArray(forKey: storageKey) ?? []
        self.scheduledETAIDs = Set(saved)
    }

    /// Schedules a local notification `leadMinutes` before `eta.etaDate`.
    public func scheduleReminder(
        for eta: BusETA,
        stop: BusStop,
        leadMinutes: Int = 2
    ) async -> Bool {
        guard Bundle.main.bundleIdentifier != nil, let etaDate = eta.etaDate else {
            return false
        }

        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else {
            lastScheduledMessage = LocalizationHelper.text(
                en: "Please allow Notifications in System Settings.",
                tc: "請在系統設定允許通知權限。"
            )
            return false
        }

        let targetDate = etaDate.addingTimeInterval(-TimeInterval(leadMinutes * 60))
        let delay = targetDate.timeIntervalSinceNow
        guard delay > 5.0 else {
            lastScheduledMessage = LocalizationHelper.text(
                en: "Arrives too soon for a \(leadMinutes) min reminder.",
                tc: "班次快將到達，無法設定提前 \(leadMinutes) 分鐘提示。"
            )
            return false
        }
        let fireTime = Date().addingTimeInterval(delay)

        let content = UNMutableNotificationContent()
        content.title = LocalizationHelper.text(
            en: "\(eta.busOperator.displayName) \(eta.route) → \(eta.localizedDestination)",
            tc: "\(eta.busOperator.displayName) \(eta.route) 往 \(eta.localizedDestination)"
        )
        content.body = LocalizationHelper.text(
            en: "Arriving soon at \(stop.localizedName) (ETA \(etaDate.formatted(date: .omitted, time: .shortened))).",
            tc: "即將到達 \(stop.localizedName)（預計 \(etaDate.formatted(date: .omitted, time: .shortened))）。"
        )
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        let request = UNNotificationRequest(identifier: "hkbus-\(eta.id)", content: content, trigger: trigger)

        do {
            try await center.add(request)
            scheduledETAIDs.insert(eta.id)
            defaults.set(Array(scheduledETAIDs), forKey: storageKey)
            lastScheduledMessage = LocalizationHelper.text(
                en: "Reminder set for \(fireTime.formatted(date: .omitted, time: .shortened))",
                tc: "已設定提示：\(fireTime.formatted(date: .omitted, time: .shortened))"
            )
            return true
        } catch {
            return false
        }
    }

    public func cancelReminder(for eta: BusETA) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["hkbus-\(eta.id)"])
        scheduledETAIDs.remove(eta.id)
        defaults.set(Array(scheduledETAIDs), forKey: storageKey)
    }

    /// Fires an immediate local notification when approaching the user's drop-off stop during navigation.
    public func sendAlightingAlert(route: String, operatorName: String, stopName: String, stopsRemaining: Int) async {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }

        let content = UNMutableNotificationContent()
        content.title = LocalizationHelper.text(
            en: "Get Ready to Drop Off (\(operatorName) \(route))",
            tc: "準備落車（\(operatorName) \(route)）"
        )
        content.body = stopsRemaining <= 0
            ? LocalizationHelper.text(
                en: "Arriving at \(stopName) now!",
                tc: "即將到達 \(stopName)！"
            )
            : LocalizationHelper.text(
                en: "\(stopsRemaining) stop(s) before \(stopName).",
                tc: "距離 \(stopName) 尚餘 \(stopsRemaining) 站。"
            )
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.5, repeats: false)
        let request = UNNotificationRequest(identifier: "hkbus-alight-\(route)-\(stopName)", content: content, trigger: trigger)
        try? await center.add(request)
    }
}
