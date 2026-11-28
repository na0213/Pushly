import Foundation
import SwiftData
import Testing
@testable import Pushly

// 基準日: 2026-11-23 は月曜日。

private let tokyo: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current
    return cal
}()

private func tokyoDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    tokyo.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? .distantPast
}

// MARK: - 曜日の集合

@MainActor
struct WeekdaySetTests {
    @Test func 曜日はカレンダーと同じ番号で保存できる() {
        let set: WeekdaySet = [.tuesday, .friday]
        // 火 = weekday 3 → bit 2、金 = weekday 6 → bit 5
        #expect(set.rawValue == 0b0100100)
        #expect(WeekdaySet(rawValue: set.rawValue) == set)
        #expect(set.contains(weekday: 3))
        #expect(set.contains(weekday: 6))
        #expect(!set.contains(weekday: 2))
    }

    @Test func 範囲外の値は無視する() {
        #expect(WeekdaySet(weekday: 0).isEmpty)
        #expect(WeekdaySet(weekday: 8).isEmpty)
        #expect(WeekdaySet(weekday: -1).isEmpty)
        // 7bit より上に余計な値が入っていても曜日として扱わない
        #expect(WeekdaySet(rawValue: 0b1_0000_0000).isEmpty)
        #expect(WeekdaySet(rawValue: 0b1_0000_0100) == .tuesday)
    }

    @Test func 選択の切り替え() {
        var set: WeekdaySet = [.monday]
        set.toggle(weekday: 3)
        #expect(set == [.monday, .tuesday])
        set.toggle(weekday: 2)
        #expect(set == .tuesday)
        set.toggle(weekday: 3)
        #expect(set.isEmpty)
    }

    @Test func 表示は月曜はじまり() {
        #expect(WeekdaySet([.friday, .tuesday]).label == "毎週 火・金")
        #expect(WeekdaySet([.sunday, .saturday]).label == "毎週 土・日")
        #expect(WeekdaySet.wednesday.label == "毎週 水")
        #expect(WeekdaySet.everyDay.label == "毎日")
        #expect(WeekdaySet([]).label == "")
    }
}

// MARK: - 次回の日付

@MainActor
struct WeeklyNextOccurrenceTests {
    @Test func いちばん近い曜日を選ぶ() {
        let next = WeekdaySet([.tuesday, .friday])
            .nextOccurrence(after: tokyoDate(2026, 11, 23, 20, 53), hour: 9, minute: 0, calendar: tokyo)
        #expect(next == tokyoDate(2026, 11, 24, 9, 0))
    }

    @Test func 今日の通知時刻がまだなら今日() {
        let next = WeekdaySet.monday
            .nextOccurrence(after: tokyoDate(2026, 11, 23, 8, 59), hour: 9, minute: 0, calendar: tokyo)
        #expect(next == tokyoDate(2026, 11, 23, 9, 0))
    }

    @Test func 今日の通知時刻を過ぎていれば来週() {
        let monday = WeekdaySet.monday
        #expect(monday.nextOccurrence(after: tokyoDate(2026, 11, 23, 9, 1), hour: 9, minute: 0, calendar: tokyo)
                == tokyoDate(2026, 11, 30, 9, 0))
        // ちょうど同時刻は「過ぎた」扱い
        #expect(monday.nextOccurrence(after: tokyoDate(2026, 11, 23, 9, 0), hour: 9, minute: 0, calendar: tokyo)
                == tokyoDate(2026, 11, 30, 9, 0))
    }

    @Test func 年をまたぐ() {
        // 2026-12-31 は木曜日
        let next = WeekdaySet.thursday
            .nextOccurrence(after: tokyoDate(2026, 12, 31, 10, 0), hour: 9, minute: 0, calendar: tokyo)
        #expect(next == tokyoDate(2027, 1, 7, 9, 0))
    }

    @Test func 曜日が未選択なら次回はない() {
        #expect(WeekdaySet([]).nextOccurrence(after: tokyoDate(2026, 11, 23), hour: 9, minute: 0, calendar: tokyo) == nil)
    }

    @Test func 夏時間で存在しない時刻でもその日に収まる() throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        // 2026-03-08（日）は 2:00〜3:00 が存在しない
        let now = try #require(newYork.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12)))
        let next = try #require(WeekdaySet.sunday.nextOccurrence(after: now, hour: 2, minute: 30, calendar: newYork))
        let comps = newYork.dateComponents([.year, .month, .day], from: next)
        #expect(comps.month == 3)
        #expect(comps.day == 8)
    }

    @Test func 指定日以降でいちばん近い回() {
        let set: WeekdaySet = [.tuesday, .friday]
        // 当日の時刻が過ぎていても、その日自体は対象にする
        #expect(set.nextOccurrence(onOrAfter: tokyoDate(2026, 11, 24, 23, 0), hour: 9, minute: 0, calendar: tokyo)
                == tokyoDate(2026, 11, 24, 9, 0))
        #expect(set.nextOccurrence(onOrAfter: tokyoDate(2026, 11, 25), hour: 9, minute: 0, calendar: tokyo)
                == tokyoDate(2026, 11, 27, 9, 0))
    }

    @Test func 編集しても今日の回は来週に飛ばない() {
        let now = tokyoDate(2026, 11, 24, 20, 0)   // 火曜の夜
        let current = tokyoDate(2026, 11, 24, 9, 0)
        let set: WeekdaySet = [.tuesday, .friday]
        // 今日の回が残っているなら、時刻だけ差し替えて今日のまま
        #expect(set.nextDate(keeping: current, now: now, hour: 8, minute: 30, calendar: tokyo)
                == tokyoDate(2026, 11, 24, 8, 30))
        // 今日の曜日を外したら次の回へ
        #expect(WeekdaySet.friday.nextDate(keeping: current, now: now, hour: 9, minute: 0, calendar: tokyo)
                == tokyoDate(2026, 11, 27, 9, 0))
        // 新規作成（今の回なし）は、これから通知できる回
        #expect(set.nextDate(keeping: nil, now: now, hour: 9, minute: 0, calendar: tokyo)
                == tokyoDate(2026, 11, 27, 9, 0))
        // 曜日を足して、より近い回ができたらそちらへ
        #expect(WeekdaySet([.wednesday, .friday])
            .nextDate(keeping: tokyoDate(2026, 11, 27, 9, 0), now: now, hour: 9, minute: 0, calendar: tokyo)
                == tokyoDate(2026, 11, 25, 9, 0))
    }

    @Test func 過ぎた回をすべて数える() {
        let set: WeekdaySet = [.tuesday, .friday]
        let passed = set.occurrences(from: tokyoDate(2026, 11, 3, 9, 0), before: tokyoDate(2026, 11, 23),
                                     hour: 9, minute: 0, calendar: tokyo)
        #expect(passed == [
            tokyoDate(2026, 11, 3, 9, 0), tokyoDate(2026, 11, 6, 9, 0),
            tokyoDate(2026, 11, 10, 9, 0), tokyoDate(2026, 11, 13, 9, 0),
            tokyoDate(2026, 11, 17, 9, 0), tokyoDate(2026, 11, 20, 9, 0),
        ])
    }

    @Test func まだ来ていない回は数えない() {
        let set: WeekdaySet = [.monday]
        // 今日の回は「過ぎた」に含めない
        #expect(set.occurrences(from: tokyoDate(2026, 11, 23, 9, 0), before: tokyoDate(2026, 11, 23),
                                hour: 9, minute: 0, calendar: tokyo).isEmpty)
        #expect(set.occurrences(from: tokyoDate(2026, 11, 30, 9, 0), before: tokyoDate(2026, 11, 23),
                                hour: 9, minute: 0, calendar: tokyo).isEmpty)
    }
}

// MARK: - 通知の枠

@MainActor
struct WeeklyNotificationSlotTests {
    @Test func 当日通知は選んだ曜日の数だけ() {
        let slots = WeekdaySet([.tuesday, .friday]).repeatingComponents(daysBefore: 0, hour: 7, minute: 30)
        #expect(slots.map(\.weekday) == [3, 6])
        #expect(slots.allSatisfy { $0.hour == 7 && $0.minute == 30 })
        // 年月日が入ると「くり返し」にならないので、必ず空であること
        #expect(slots.allSatisfy { $0.year == nil && $0.month == nil && $0.day == nil })
    }

    @Test func 前日通知は1日前の曜日にずれる() {
        #expect(WeekdaySet([.tuesday, .friday]).repeatingComponents(daysBefore: 1, hour: 20, minute: 0).map(\.weekday) == [2, 5])
    }

    @Test func 日曜の前日は土曜() {
        #expect(WeekdaySet.sunday.repeatingComponents(daysBefore: 1, hour: 20, minute: 0).map(\.weekday) == [7])
    }

    @Test func 七日以上前は曜日が一周する() {
        #expect(WeekdaySet.tuesday.repeatingComponents(daysBefore: 8, hour: 9, minute: 0).map(\.weekday) == [2])
    }

    @Test func 毎日なら1枠にまとめる() {
        let slots = WeekdaySet.everyDay.repeatingComponents(daysBefore: 1, hour: 9, minute: 0)
        #expect(slots.count == 1)
        #expect(slots.first?.weekday == nil)
        #expect(slots.first?.hour == 9)
    }

    @Test func 未選択なら枠は使わない() {
        #expect(WeekdaySet([]).repeatingComponents(daysBefore: 0, hour: 9, minute: 0).isEmpty)
    }
}

// MARK: - 繰り越しと保存

@MainActor
struct WeeklyEventStorageTests {
    /// SwiftData は container が解放された後に context を触ると落ちる。
    /// 復元処理はテスト終了後も裏で通知を組み直すため、プロセスの間ずっと強参照で持つ。
    private static var retainedContainers: [ModelContainer] = []

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        let schema = Schema([Category.self, Template.self, NotificationRule.self, Event.self])
        container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
        Self.retainedContainers.append(container)
    }

    private func makeWeeklyEvent(_ weekdays: WeekdaySet, date: Date, keepsHistory: Bool) -> Event {
        let event = Event(name: "テスト予定", category: nil, scheduledDate: date)
        event.status = .recurring
        event.recurringWeekdays = weekdays
        event.weeklyKeepsHistory = keepsHistory
        event.seriesID = UUID()
        event.memo = "メモ"
        event.amount = 3000
        event.notifyHour = 9
        event.notifyMinute = 0
        event.setImages([Data([1, 2, 3])])
        context.insert(event)
        return event
    }

    private func completedEvents() throws -> [Event] {
        try context.fetch(FetchDescriptor<Event>(
            predicate: #Predicate { $0.statusRaw == "completed" },
            sortBy: [SortDescriptor(\Event.scheduledDate)]
        ))
    }

    @Test func 曜日が未設定なら毎週の予定ではない() {
        let event = Event(name: "テスト予定", category: nil, scheduledDate: .now)
        #expect(event.recurringWeekdays == nil)
        #expect(event.weeklyKeepsHistory == false)
        event.recurringWeekdays = []
        #expect(event.recurringWeekdays == nil)
        #expect(event.recurringWeekdaysRaw == nil)
    }

    @Test func 履歴を残さない設定では日付だけ進む() throws {
        let event = makeWeeklyEvent([.tuesday, .friday], date: tokyoDate(2026, 11, 3, 9, 0), keepsHistory: false)
        let originalID = event.id

        RecurringScheduler.advanceWeekly(event: event, weekdays: [.tuesday, .friday],
                                         today: tokyoDate(2026, 11, 23), context: context, calendar: tokyo)
        try context.save()

        #expect(event.scheduledDate == tokyoDate(2026, 11, 24, 9, 0))
        #expect(event.status == .recurring)
        #expect(event.id == originalID)
        #expect(try completedEvents().isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<Event>()) == 1)
    }

    @Test func 履歴を残す設定では過ぎた回がすべて履歴になる() throws {
        let event = makeWeeklyEvent([.tuesday, .friday], date: tokyoDate(2026, 11, 10, 9, 0), keepsHistory: true)

        RecurringScheduler.advanceWeekly(event: event, weekdays: [.tuesday, .friday],
                                         today: tokyoDate(2026, 11, 23), context: context, calendar: tokyo)
        try context.save()

        let history = try completedEvents()
        #expect(history.map(\.scheduledDate) == [
            tokyoDate(2026, 11, 10, 9, 0), tokyoDate(2026, 11, 13, 9, 0),
            tokyoDate(2026, 11, 17, 9, 0), tokyoDate(2026, 11, 20, 9, 0),
        ])
        #expect(history.allSatisfy { $0.completedAt == $0.scheduledDate })
        #expect(history.allSatisfy { $0.seriesID == event.seriesID })
        #expect(history.allSatisfy { $0.amount == 3000 && $0.memo == "メモ" })
        // 毎週コピーすると容量が増え続けるため、画像は履歴に複製しない
        #expect(history.allSatisfy { $0.allImages.isEmpty })
        #expect(event.allImages.count == 1)
        #expect(event.scheduledDate == tokyoDate(2026, 11, 24, 9, 0))
        #expect(event.status == .recurring)
    }

    @Test func 今日が予定日なら今日で止まる() throws {
        let event = makeWeeklyEvent([.monday], date: tokyoDate(2026, 11, 16, 9, 0), keepsHistory: false)
        RecurringScheduler.advanceWeekly(event: event, weekdays: [.monday],
                                         today: tokyoDate(2026, 11, 23), context: context, calendar: tokyo)
        #expect(event.scheduledDate == tokyoDate(2026, 11, 23, 9, 0))
    }

    @Test func バックアップに曜日と履歴の設定が入る() throws {
        let event = makeWeeklyEvent([.tuesday, .friday], date: tokyoDate(2026, 11, 24, 9, 0), keepsHistory: true)
        let id = event.id
        try context.save()

        let data = try BackupManager.exportArchiveData(context: context)
        try BackupManager.importData(data, context: context)

        let restored = try #require(try context.fetch(FetchDescriptor<Event>()).first { $0.id == id })
        #expect(restored.recurringWeekdays == [.tuesday, .friday])
        #expect(restored.weeklyKeepsHistory)
        #expect(restored.recurringIntervalMonths == nil)
        #expect(restored.scheduledDate == tokyoDate(2026, 11, 24, 9, 0))
    }

    @Test func 古いバックアップもそのまま読める() throws {
        // 曜日の項目が無い、以前のバージョンで書き出したファイル
        let json = """
        {
          "version": 1,
          "exportedAt": "2026-09-01T00:00:00Z",
          "categories": [],
          "events": [{
            "id": "11111111-1111-1111-1111-111111111111",
            "name": "テスト予定",
            "scheduledDate": "2026-12-10T00:00:00Z",
            "memo": "",
            "urlString": "",
            "statusRaw": "recurring",
            "notifyHour": 9,
            "notifyMinute": 0,
            "recurringIntervalMonths": 3,
            "recurringAnchorDay": 10,
            "notificationRules": []
          }]
        }
        """
        try BackupManager.importData(Data(json.utf8), context: context)

        let restored = try #require(try context.fetch(FetchDescriptor<Event>()).first)
        #expect(restored.recurringIntervalMonths == 3)
        #expect(restored.recurringWeekdays == nil)
        #expect(restored.weeklyKeepsHistory == false)
    }
}
