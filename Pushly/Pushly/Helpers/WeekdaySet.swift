import Foundation

/// 毎週くり返す曜日の集合。
///
/// `Calendar` の weekday（1=日 … 7=土）を bit 0〜6 に対応させ、SwiftData には rawValue（Int）で保存する。
/// 曜日まわりの日付計算はここに集約し、画面・繰り越し・通知はすべてこの型を通す。
nonisolated struct WeekdaySet: OptionSet, Hashable {
    let rawValue: Int

    static let daysPerWeek = 7
    private static let validWeekdays = 1...daysPerWeek

    static let sunday = WeekdaySet(weekday: 1)
    static let monday = WeekdaySet(weekday: 2)
    static let tuesday = WeekdaySet(weekday: 3)
    static let wednesday = WeekdaySet(weekday: 4)
    static let thursday = WeekdaySet(weekday: 5)
    static let friday = WeekdaySet(weekday: 6)
    static let saturday = WeekdaySet(weekday: 7)
    static let everyDay = WeekdaySet(rawValue: (1 << daysPerWeek) - 1)

    /// 画面に並べる順番（月曜はじまり）。
    static let displayOrder = [2, 3, 4, 5, 6, 7, 1]

    /// 曜日に対応しない bit は捨てる。
    init(rawValue: Int) {
        self.rawValue = rawValue & ((1 << Self.daysPerWeek) - 1)
    }

    /// `Calendar` の weekday（1=日 … 7=土）から作る。範囲外は空集合。
    init(weekday: Int) {
        self.init(rawValue: Self.validWeekdays.contains(weekday) ? 1 << (weekday - 1) : 0)
    }

    // MARK: - 選択

    func contains(weekday: Int) -> Bool {
        let day = WeekdaySet(weekday: weekday)
        return !day.isEmpty && contains(day)
    }

    mutating func toggle(weekday: Int) {
        formSymmetricDifference(WeekdaySet(weekday: weekday))
    }

    // MARK: - 表示

    static func shortName(forWeekday weekday: Int) -> String {
        let names = ["日", "月", "火", "水", "木", "金", "土"]
        return validWeekdays.contains(weekday) ? names[weekday - 1] : ""
    }

    /// 「毎週 火・金」「毎日」のような表示文字列。未選択なら空文字。
    var label: String {
        if isEmpty { return "" }
        if self == .everyDay { return "毎日" }
        let names = Self.displayOrder
            .filter { contains(weekday: $0) }
            .map { Self.shortName(forWeekday: $0) }
        return "毎週 " + names.joined(separator: "・")
    }

    // MARK: - 日付計算

    /// `day` の日付以降でいちばん近い回。当日の時刻が過ぎていても当日を含む。
    func nextOccurrence(onOrAfter day: Date, hour: Int, minute: Int, calendar: Calendar = .current) -> Date? {
        let start = calendar.startOfDay(for: day)
        for offset in 0..<Self.daysPerWeek {
            guard let candidate = calendar.date(byAdding: .day, value: offset, to: start),
                  contains(weekday: calendar.component(.weekday, from: candidate)) else { continue }
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: candidate) ?? candidate
        }
        return nil
    }

    /// `now` より後でいちばん近い回。当日の時刻を過ぎていれば次の曜日になる。
    func nextOccurrence(after now: Date, hour: Int, minute: Int, calendar: Calendar = .current) -> Date? {
        guard let first = nextOccurrence(onOrAfter: now, hour: hour, minute: minute, calendar: calendar) else { return nil }
        if first > now { return first }
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
        return nextOccurrence(onOrAfter: tomorrow, hour: hour, minute: minute, calendar: calendar)
    }

    /// 保存時の次回日付。
    /// 今日の回がすでに一覧に出ているなら、編集しただけで来週へ飛ばないよう今日のまま時刻だけ差し替える。
    func nextDate(keeping current: Date?, now: Date, hour: Int, minute: Int, calendar: Calendar = .current) -> Date? {
        if let current,
           calendar.isDate(current, inSameDayAs: now),
           contains(weekday: calendar.component(.weekday, from: current)) {
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: current) ?? current
        }
        return nextOccurrence(after: now, hour: hour, minute: minute, calendar: calendar)
    }

    /// `first` から始めて `day` の前日までに過ぎた回（`first` 自身を含む）。
    func occurrences(
        from first: Date,
        before day: Date,
        hour: Int,
        minute: Int,
        calendar: Calendar = .current
    ) -> [Date] {
        let limit = calendar.startOfDay(for: day)
        var result: [Date] = []
        var current = first
        while current < limit {
            result.append(current)
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: current)),
                  let next = nextOccurrence(onOrAfter: nextDay, hour: hour, minute: minute, calendar: calendar) else { break }
            current = next
        }
        return result
    }

    // MARK: - 通知

    /// 曜日固定でくり返す通知の発火条件。1要素が iOS の通知枠1つに対応する。
    ///
    /// 年月日を入れないことで `repeats: true` のまま鳴り続ける。
    /// 毎日の場合は曜日を省いて1枠にまとめ、64件の上限を節約する。
    func repeatingComponents(daysBefore: Int, hour: Int, minute: Int) -> [DateComponents] {
        if isEmpty { return [] }
        if self == .everyDay { return [DateComponents(hour: hour, minute: minute)] }
        return Self.validWeekdays.filter { contains(weekday: $0) }.map { weekday in
            let shifted = (weekday - 1 - daysBefore) % Self.daysPerWeek
            let index = (shifted + Self.daysPerWeek) % Self.daysPerWeek
            return DateComponents(hour: hour, minute: minute, weekday: index + 1)
        }
    }
}
