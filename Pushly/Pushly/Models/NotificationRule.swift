import Foundation
import SwiftData

enum NotificationTiming: String, Codable, CaseIterable {
    case sameDay, dayBefore, weekBefore, monthBefore, custom

    var label: String {
        switch self {
        case .sameDay:     "当日"
        case .dayBefore:   "1日前"
        case .weekBefore:  "1週間前"
        case .monthBefore: "1ヶ月前"
        case .custom:      "カスタム"
        }
    }

    func daysBefore(custom: Int?) -> Int {
        switch self {
        case .sameDay:     0
        case .dayBefore:   1
        case .weekBefore:  7
        case .monthBefore: 30
        case .custom:      custom ?? 0
        }
    }
}

@Model
final class NotificationRule {
    var id: UUID = UUID()
    var timingRaw: String = NotificationTiming.dayBefore.rawValue
    var customDaysBefore: Int?
    var message: String = ""
    var isEnabled: Bool = true

    var template: Template?
    var event: Event?

    var timing: NotificationTiming {
        get { NotificationTiming(rawValue: timingRaw) ?? .dayBefore }
        set { timingRaw = newValue.rawValue }
    }

    init(timing: NotificationTiming, message: String, customDaysBefore: Int? = nil) {
        self.id = UUID()
        self.timingRaw = timing.rawValue
        self.message = message
        self.customDaysBefore = customDaysBefore
    }
}
