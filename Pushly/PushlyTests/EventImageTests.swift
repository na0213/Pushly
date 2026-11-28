import Foundation
import SwiftData
import Testing
@testable import Pushly

/// 作成・編集画面で保存したときの画像の扱い。
@MainActor
struct EventImageTests {
    /// SwiftData は container が解放された後に model を触ると落ちるため、強参照で持ち続ける。
    private static var retainedContainers: [ModelContainer] = []

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    private let first = Data([1])
    private let second = Data([2])
    private let third = Data([3])

    init() throws {
        let schema = Schema([Category.self, Template.self, NotificationRule.self, Event.self])
        container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
        Self.retainedContainers.append(container)
    }

    private func makeEvent(images: [Data]) throws -> Event {
        let event = Event(name: "テスト予定", category: nil, scheduledDate: .now)
        event.setImages(images)
        context.insert(event)
        try context.save()
        return event
    }

    // MARK: - Premium が反映されていないとき

    @Test func 未購入のまま保存しても今ある画像は残る() throws {
        let event = try makeEvent(images: [first, second])
        event.applyEditedImages([first, second], isPremium: false)
        try context.save()
        #expect(event.allImages == [first, second])
    }

    @Test func 未購入のときは画面側の画像が空でも今ある画像は残る() throws {
        let event = try makeEvent(images: [first, second])
        event.applyEditedImages([], isPremium: false)
        try context.save()
        #expect(event.allImages == [first, second])
    }

    @Test func 未購入のときは画像を増やせない() throws {
        let event = try makeEvent(images: [first])
        event.applyEditedImages([first, second, third], isPremium: false)
        #expect(event.allImages == [first])
    }

    @Test func 未購入で新しく作る予定には画像が付かない() throws {
        let event = try makeEvent(images: [])
        event.applyEditedImages([first], isPremium: false)
        #expect(event.allImages.isEmpty)
    }

    // MARK: - Premium のとき

    @Test func 購入済みなら画像を追加できる() throws {
        let event = try makeEvent(images: [first])
        event.applyEditedImages([first, second], isPremium: true)
        #expect(event.allImages == [first, second])
    }

    @Test func 購入済みなら画像を減らせる() throws {
        let event = try makeEvent(images: [first, second])
        event.applyEditedImages([second], isPremium: true)
        #expect(event.allImages == [second])
    }

    @Test func 購入済みなら画像をすべて消せる() throws {
        let event = try makeEvent(images: [first, second])
        event.applyEditedImages([], isPremium: true)
        #expect(event.allImages.isEmpty)
    }
}
