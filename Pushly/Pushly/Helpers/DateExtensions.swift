import Foundation

extension Date {
    func formattedYMD() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy.MM.dd"
        return f.string(from: self)
    }

    func formattedYM() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy.MM"
        return f.string(from: self)
    }

    func formattedYMDHm() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy.MM.dd HH:mm"
        return f.string(from: self)
    }

    var daysFromNow: Int {
        Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: self)).day ?? 0
    }

    func startOfDay() -> Date {
        Calendar.current.startOfDay(for: self)
    }
}
