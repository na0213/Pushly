import Foundation
import SwiftData
import WidgetKit
import UserNotifications

enum DataEraser {
    /// すべてのユーザーデータを削除する（予定・カテゴリ・通知ルール・画像）
    /// iCloud 同期経由でクラウド上のデータも削除される
    @MainActor
    static func eraseAllData(context: ModelContext) {
        // 通知をすべてキャンセル
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()

        // 各レコードを個別に削除（CloudKit へ削除イベントを発行させるため）
        if let events = try? context.fetch(FetchDescriptor<Event>()) {
            for event in events { context.delete(event) }
        }
        if let rules = try? context.fetch(FetchDescriptor<NotificationRule>()) {
            for rule in rules { context.delete(rule) }
        }
        if let categories = try? context.fetch(FetchDescriptor<Category>()) {
            for category in categories { context.delete(category) }
        }
        if let templates = try? context.fetch(FetchDescriptor<Template>()) {
            for template in templates { context.delete(template) }
        }

        try? context.save()

        // Widget スナップショットをクリア
        if let url = WidgetSharedConstants.snapshotURL {
            try? FileManager.default.removeItem(at: url)
        }
        WidgetCenter.shared.reloadAllTimelines()

        // 再 seed をその場で実行（カテゴリ管理画面が即時更新されるように）
        seedDefaultCategoriesIfNeeded(context: context)
        try? context.save()
    }
}
