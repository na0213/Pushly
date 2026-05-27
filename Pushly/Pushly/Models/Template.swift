import Foundation
import SwiftData

@Model
final class Template {
    var id: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date.now
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var isOneShot: Bool = false
    var notifyHour: Int = 9
    var notifyMinute: Int = 0

    var category: Category?

    @Relationship(deleteRule: .cascade, inverse: \NotificationRule.template)
    var notificationRules: [NotificationRule]?

    @Relationship(deleteRule: .cascade, inverse: \Event.template)
    var events: [Event]?

    init() {}
}
