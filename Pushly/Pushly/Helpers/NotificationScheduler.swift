import UserNotifications
import SwiftData

@MainActor
final class NotificationScheduler {
    static let shared = NotificationScheduler()
    private let center = UNUserNotificationCenter.current()

    private init() {}

    // MARK: - Authorization

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    // MARK: - Schedule

    func scheduleNotifications(for event: Event, context: ModelContext? = nil) async {
        if let context {
            try? context.save()
        }

        cancelNotifications(for: event)

        guard let rules = event.template?.notificationRules else { return }
        let enabledRules = rules.filter(\.isEnabled)

        var ids: [String] = []

        let hour = event.template?.notifyHour ?? 9
        let minute = event.template?.notifyMinute ?? 0

        for rule in enabledRules {
            let daysBefore = rule.timing.daysBefore(custom: rule.customDaysBefore)

            guard let fireDate = Calendar.current.date(byAdding: .day, value: -daysBefore, to: event.scheduledDate) else {
                continue
            }

            let fireAt = fireTimeOnDate(fireDate, hour: hour, minute: minute)
            guard fireAt > .now else { continue }

            let id = "event-\(event.id)-rule-\(rule.id)"
            let content = UNMutableNotificationContent()
            content.title = event.name
            content.body = rule.message.isEmpty ? event.name : rule.message
            content.sound = .default

            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireAt)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)

            do {
                try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                ids.append(id)
            } catch {
                #if DEBUG
                print("Notification schedule failed: \(error)")
                #endif
            }
        }

        event.pendingNotificationIDs = ids
    }

    // MARK: - Cancel

    func cancelNotifications(for event: Event) {
        let ids = event.pendingNotificationIDs
        if !ids.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
        event.pendingNotificationIDs = []
    }

    // MARK: - Follow-up

    func scheduleFollowUp(for event: Event, months: Int) async {
        guard let fireDate = Calendar.current.date(byAdding: .month, value: months, to: event.scheduledDate) else {
            return
        }

        let hour = event.template?.notifyHour ?? 9
        let minute = event.template?.notifyMinute ?? 0
        let fireAt = fireTimeOnDate(fireDate, hour: hour, minute: minute)
        guard fireAt > .now else { return }

        let id = "followup-\(event.id)"
        let content = UNMutableNotificationContent()
        content.title = event.name
        content.body = "前回の\(event.name)から\(months)ヶ月たちました。予定をたてますか？"
        content.sound = .default

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireAt)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)

        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            event.pendingNotificationIDs.append(id)
        } catch {
            #if DEBUG
            print("Follow-up schedule failed: \(error)")
            #endif
        }
    }

    // MARK: - Pending Count

    func currentPendingCount() async -> Int {
        await center.pendingNotificationRequests().count
    }

    // MARK: - Private

    private func fireTimeOnDate(_ date: Date, hour: Int, minute: Int) -> Date {
        Calendar.current.date(
            bySettingHour: hour,
            minute: minute,
            second: 0,
            of: date
        ) ?? date
    }
}
