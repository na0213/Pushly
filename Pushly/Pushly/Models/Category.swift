import Foundation
import SwiftData

@Model
final class Category {
    var id: UUID = UUID()
    var name: String = ""
    var hexColor: String = "#6b8fb8"
    var createdAt: Date = Date.now
    var sortOrder: Int = 0
    var isHidden: Bool = false

    @Relationship(inverse: \Template.category)
    var templates: [Template]?

    @Relationship(inverse: \Event.category)
    var events: [Event]?

    init(name: String, hexColor: String, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.hexColor = hexColor
        self.createdAt = .now
        self.sortOrder = sortOrder
    }
}
