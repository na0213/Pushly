import Foundation
import SwiftData

enum EventStatus: String, Codable {
    case scheduled, completed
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
    var followUpMonths: Int?
    var followUpFired: Bool = false
    var pendingNotificationIDs: [String] = []

    var category: Category?
    var template: Template?

    var status: EventStatus {
        get { EventStatus(rawValue: statusRaw) ?? .scheduled }
        set { statusRaw = newValue.rawValue }
    }

    init(name: String, category: Category?, scheduledDate: Date, template: Template?) {
        self.id = UUID()
        self.name = name
        self.category = category
        self.scheduledDate = scheduledDate
        self.template = template
    }
}
