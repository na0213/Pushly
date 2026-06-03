import Foundation
import SwiftData

func migrateTemplateRulesToEventsIfNeeded(context: ModelContext) {
    let key = "didMigrateNotificationRulesToEvents"
    guard !UserDefaults.standard.bool(forKey: key) else { return }
    UserDefaults.standard.set(true, forKey: key)
}

/// v0.6 でストック (.reminder) を廃止。既存の .reminder Event を削除する。
/// テストユーザー不在のためデータ移行は行わず、単純削除。
@MainActor
func deleteReminderEventsIfNeeded(context: ModelContext) {
    let key = "didDeleteReminderEventsV06"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let descriptor = FetchDescriptor<Event>(
        predicate: #Predicate { $0.statusRaw == "reminder" }
    )
    guard let reminders = try? context.fetch(descriptor) else {
        UserDefaults.standard.set(true, forKey: key)
        return
    }

    // 通知の取り消しは起動時の NotificationPlanner.rebuild（全置換）が一括で行うため不要。
    for reminder in reminders {
        context.delete(reminder)
    }

    try? context.save()
    UserDefaults.standard.set(true, forKey: key)

    #if DEBUG
    print("[Pushly] v0.6 migration: deleted \(reminders.count) reminder events")
    #endif
}

/// v0.7: 定期シリーズに安定した seriesID を付与する一度きりの移行。
///
/// それまで履歴は「予定名＋カテゴリ」で同一性を判定していたため、定期予定をリネームすると
/// 履歴が分裂していた。既存データについて、定期シリーズと判定できるグループに共有の
/// seriesID を backfill し、以後は名前に依存せずグループ化できるようにする。
///
/// 「定期シリーズ」の判定: 同一(name, category)グループ内に .recurring の Event があるか、
/// いずれかの Event が recurringSourceID を持つ（過去サイクルの連結痕跡）場合。
/// 単発予定は対象外（seriesID は nil のまま＝従来どおり名前でグループ化）。
@MainActor
func backfillSeriesIDsIfNeeded(context: ModelContext) {
    let key = "didBackfillSeriesIDsV07"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let descriptor = FetchDescriptor<Event>()
    guard let allEvents = try? context.fetch(descriptor) else {
        UserDefaults.standard.set(true, forKey: key)
        return
    }

    // (name, categoryID) でグルーピング
    var groups: [String: [Event]] = [:]
    for event in allEvents {
        let categoryKey = event.category?.id.uuidString ?? "none"
        groups["\(event.name)|\(categoryKey)", default: []].append(event)
    }

    var didChange = false
    for (_, members) in groups {
        // 定期シリーズか判定
        let isRecurringSeries = members.contains {
            $0.status == .recurring || $0.recurringSourceID != nil
        }
        guard isRecurringSeries else { continue }

        // 既存の seriesID があれば再利用、なければ新規発行して全員に共有
        let sharedID = members.compactMap(\.seriesID).first ?? UUID()
        for event in members where event.seriesID == nil {
            event.seriesID = sharedID
            didChange = true
        }
    }

    if didChange {
        try? context.save()
    }
    UserDefaults.standard.set(true, forKey: key)

    #if DEBUG
    print("[Pushly] v0.7 migration: backfilled seriesIDs (changed=\(didChange))")
    #endif
}

/// 重複カテゴリを統合し、不要な旧カテゴリを削除する（毎回起動時に実行）
@MainActor
func deduplicateCategories(context: ModelContext) {
    var descriptor = FetchDescriptor<Category>()
    descriptor.sortBy = [SortDescriptor(\Category.sortOrder)]
    guard let allCategories = try? context.fetch(descriptor),
          allCategories.count > 0 else { return }

    // 同名カテゴリの重複を統合（最初の1件を残す）
    var seen: [String: Category] = [:]
    var didChange = false
    for category in allCategories {
        if let existing = seen[category.name] {
            let eventDescriptor = FetchDescriptor<Event>()
            if let events = try? context.fetch(eventDescriptor) {
                for event in events where event.category?.id == category.id {
                    event.category = existing
                }
            }
            context.delete(category)
            didChange = true
        } else {
            seen[category.name] = category
        }
    }

    // 旧デフォルトカテゴリ（車、免許）を削除（イベントが紐づいていない場合のみ）
    let legacyNames: Set<String> = ["車", "免許"]
    for name in legacyNames {
        if let category = seen[name] {
            let eventDescriptor = FetchDescriptor<Event>()
            let events = (try? context.fetch(eventDescriptor)) ?? []
            let hasEvents = events.contains { $0.category?.id == category.id }
            if !hasEvents {
                context.delete(category)
                didChange = true
            }
        }
    }

    if didChange {
        try? context.save()
    }
}
