import Foundation
import SwiftData
import Testing
@testable import Pushly

/// 毎週の予定の履歴では、画像をコピーせず、元の毎週の予定の画像を見せる。
@MainActor
struct WeeklyHistoryImagesTests {
    /// SwiftData は container が解放された後に model を触ると落ちるため、強参照で持ち続ける。
    private static var retainedContainers: [ModelContainer] = []

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    private let photo = Data([1, 2, 3])
    private let ownPhoto = Data([9])

    init() throws {
        let schema = Schema([Category.self, Template.self, NotificationRule.self, Event.self])
        container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
        Self.retainedContainers.append(container)
    }

    /// 画像つきの毎週の予定
    private func makeWeekly(seriesID: UUID = UUID()) -> Event {
        let event = Event(name: "ごみ出し", category: nil, scheduledDate: .now)
        event.status = .recurring
        event.recurringWeekdays = [.tuesday, .friday]
        event.seriesID = seriesID
        event.setImages([photo])
        context.insert(event)
        return event
    }

    /// 毎週の予定から作られる履歴（RecurringScheduler.insertWeeklyHistory と同じ形）
    private func makeWeeklyHistory(of weekly: Event) -> Event {
        let record = Event(name: weekly.name, category: nil, scheduledDate: .now)
        record.status = .completed
        record.completedAt = .now
        record.recurringWeekdaysRaw = weekly.recurringWeekdaysRaw
        record.seriesID = weekly.seriesID
        context.insert(record)
        return record
    }

    @Test func 毎週の履歴では元の毎週の予定の画像を見せる() {
        let weekly = makeWeekly()
        let record = makeWeeklyHistory(of: weekly)
        let source = WeeklyHistoryImages.source(for: record, among: [weekly])
        #expect(source === weekly)
        #expect(source?.allImages == [photo])
    }

    @Test func 毎週の予定に後から足した画像も履歴で見える() {
        let weekly = makeWeekly()
        let record = makeWeeklyHistory(of: weekly)
        weekly.setImages([photo, ownPhoto])
        #expect(WeeklyHistoryImages.source(for: record, among: [weekly])?.allImages == [photo, ownPhoto])
    }

    @Test func 履歴に自分の画像があればそちらを見せる() {
        let weekly = makeWeekly()
        let record = makeWeeklyHistory(of: weekly)
        record.setImages([ownPhoto])
        #expect(WeeklyHistoryImages.source(for: record, among: [weekly]) == nil)
    }

    @Test func 別のシリーズの画像は見せない() {
        let weekly = makeWeekly()
        let other = makeWeekly()
        let record = makeWeeklyHistory(of: weekly)
        #expect(WeeklyHistoryImages.source(for: record, among: [other]) == nil)
    }

    @Test func 毎週の予定を削除したあとは見せない() {
        let weekly = makeWeekly()
        let record = makeWeeklyHistory(of: weekly)
        #expect(WeeklyHistoryImages.source(for: record, among: []) == nil)
    }

    @Test func 月や年の履歴は対象外() {
        let monthly = Event(name: "歯医者", category: nil, scheduledDate: .now)
        monthly.status = .recurring
        monthly.recurringIntervalMonths = 3
        monthly.seriesID = UUID()
        monthly.setImages([photo])
        context.insert(monthly)

        let record = Event(name: "歯医者", category: nil, scheduledDate: .now)
        record.status = .completed
        record.recurringIntervalMonths = 3
        record.seriesID = monthly.seriesID
        context.insert(record)

        #expect(WeeklyHistoryImages.source(for: record, among: [monthly]) == nil)
    }

    @Test func 毎週の予定そのものは対象外() {
        let weekly = makeWeekly()
        weekly.setImages([])
        #expect(WeeklyHistoryImages.source(for: weekly, among: [weekly]) == nil)
    }
}
