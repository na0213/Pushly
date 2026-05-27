import Foundation

enum NotificationTimeStore {
    private static let hourKey = "notificationHour"
    private static let minuteKey = "notificationMinute"

    static var hour: Int {
        get {
            let val = UserDefaults.standard.integer(forKey: hourKey)
            return UserDefaults.standard.object(forKey: hourKey) == nil ? 9 : val
        }
        set { UserDefaults.standard.set(newValue, forKey: hourKey) }
    }

    static var minute: Int {
        get { UserDefaults.standard.integer(forKey: minuteKey) }
        set { UserDefaults.standard.set(newValue, forKey: minuteKey) }
    }

    static var date: Date {
        get {
            Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? Date()
        }
        set {
            let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            hour = comps.hour ?? 9
            minute = comps.minute ?? 0
        }
    }

    static var displayText: String {
        String(format: "%02d:%02d", hour, minute)
    }
}
