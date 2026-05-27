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

        guard let rules = event.notificationRules, !rules.isEmpty else {
            #if DEBUG
            print("[Pushly] scheduleNotifications: no notificationRules for '\(event.name)'")
            #endif
            return
        }

        let enabledRules = rules.filter(\.isEnabled)

        #if DEBUG
        print("[Pushly] scheduleNotifications: '\(event.name)' has \(enabledRules.count) enabled rules, notifyTime=\(event.notifyHour):\(String(format: "%02d", event.notifyMinute))")
        #endif

        var ids: [String] = []

        let hour = event.notifyHour
        let minute = event.notifyMinute

        for rule in enabledRules {
            let daysBefore = rule.timing.daysBefore(custom: rule.customDaysBefore)

            guard let fireDate = Calendar.current.date(byAdding: .day, value: -daysBefore, to: event.scheduledDate) else {
                continue
            }

            let fireAt = fireTimeOnDate(fireDate, hour: hour, minute: minute)

            #if DEBUG
            print("[Pushly]   rule '\(rule.timing.label)' (\(daysBefore) days before): fireAt=\(fireAt), now=\(Date.now), willSchedule=\(fireAt > .now)")
            #endif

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
                #if DEBUG
                print("[Pushly]   ✓ scheduled '\(id)'")
                #endif
            } catch {
                #if DEBUG
                print("[Pushly]   ✗ schedule failed: \(error)")
                #endif
            }
        }

        event.pendingNotificationIDs = ids

        #if DEBUG
        let pending = await center.pendingNotificationRequests()
        print("[Pushly] Total pending notifications: \(pending.count)")
        #endif
    }

    // MARK: - Reminder Notification

    func scheduleReminderNotification(for reminder: Event, context: ModelContext? = nil) async {
        guard reminder.status == .reminder,
              let intervalMonths = reminder.reminderIntervalMonths, intervalMonths > 0,
              let lastCompleted = reminder.lastCompletedDate else { return }

        if let context { try? context.save() }

        let existingIDs = reminder.pendingNotificationIDs.filter { $0.hasPrefix("reminder-") }
        if !existingIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: existingIDs)
        }

        guard let fireDate = Calendar.current.date(byAdding: .month, value: intervalMonths, to: lastCompleted) else { return }

        let fireAt = fireTimeOnDate(fireDate, hour: reminder.notifyHour, minute: reminder.notifyMinute)
        guard fireAt > .now else { return }

        let id = "reminder-\(reminder.id)"
        let content = UNMutableNotificationContent()
        content.title = reminder.name
        content.body = "前回から\(intervalMonths)ヶ月が経ちました"
        content.sound = .default

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireAt)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)

        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            reminder.pendingNotificationIDs.append(id)
        } catch {
            #if DEBUG
            print("[Pushly] reminder notification schedule failed: \(error)")
            #endif
        }
    }

    // MARK: - Cancel

    func cancelNotifications(for event: Event) {
        let ids = event.pendingNotificationIDs
        if !ids.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
        event.pendingNotificationIDs = []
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
