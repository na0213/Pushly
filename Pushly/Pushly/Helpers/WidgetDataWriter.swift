import Foundation
import SwiftData
import WidgetKit

enum WidgetDataWriter {
    /// 現在の scheduled イベントから直近のものを書き出し、Widget をリロードする
    @MainActor
    static func updateSnapshot(context: ModelContext) {
        // ウィジェットは無料機能のため、課金状態に関わらず直近の予定を書き出す。
        // ホーム画面と同じく scheduled（単発）と recurring（定期予定の次回）の両方を対象にする。
        let now = Calendar.current.startOfDay(for: .now)
        var descriptor = FetchDescriptor<Event>(
            predicate: #Predicate { $0.statusRaw == "scheduled" || $0.statusRaw == "recurring" }
        )
        descriptor.sortBy = [SortDescriptor(\Event.scheduledDate)]

        let events = (try? context.fetch(descriptor)) ?? []
        let upcoming = events.filter { $0.scheduledDate >= now || Calendar.current.isDateInToday($0.scheduledDate) }

        let snapshots = upcoming.prefix(5).map { event in
            WidgetEventSnapshot(
                id: event.id,
                name: event.name,
                scheduledDate: event.scheduledDate,
                categoryName: event.category?.name ?? "",
                categoryHexColor: event.category?.hexColor ?? "#888888"
            )
        }

        let snapshot = WidgetSnapshot(events: Array(snapshots), updatedAt: .now)
        write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func write(_ snapshot: WidgetSnapshot) {
        guard let url = WidgetSharedConstants.snapshotURL else { return }
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: url, options: .atomic)
        } catch {
            // 書き込み失敗時は無視（Widget は古いデータを表示）
        }
    }
}
