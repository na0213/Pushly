import Foundation
import SwiftData

enum EventStatus: String, Codable {
    case scheduled, completed, reminder
}

@Model
final class Event {
    var id: UUID = UUID()
    var name: String = ""
    var scheduledDate: Date = Date.now
    var memo: String = ""
    var urlString: String = ""
    var amount: Decimal?
    var statusRaw: String = EventStatus.scheduled.rawValue
    var completedAt: Date?
    var notifyHour: Int = 9
    var notifyMinute: Int = 0
    var pendingNotificationIDs: [String] = []
    var reminderIntervalMonths: Int?
    var lastCompletedDate: Date?

    var category: Category?
    var template: Template?

    @Relationship(deleteRule: .cascade, inverse: \NotificationRule.event)
    var notificationRules: [NotificationRule]?

    var status: EventStatus {
        get { EventStatus(rawValue: statusRaw) ?? .scheduled }
        set { statusRaw = newValue.rawValue }
    }

    init(name: String, category: Category?, scheduledDate: Date) {
        self.id = UUID()
        self.name = name
        self.category = category
        self.scheduledDate = scheduledDate
    }
}
