import Foundation
import SwiftData
import BackgroundTasks

/// 定期予定 (.recurring) の自動完了+次回作成ロジック。
///
/// - 起動時 (`processRecurringEvents`) と
/// - バックグラウンド更新時 (`BGAppRefreshTask`) と
/// - フォアグラウンド復帰時 (`scenePhase.active`) に呼び出される。
///
/// 動作:
/// 1. status == .recurring で scheduledDate <= 今日 の Event を取得
/// 2. 該当 Event を .completed にして履歴に残す (completedAt = scheduledDate)
/// 3. 同設定で新しい .recurring Event を次回発生日 (scheduledDate + intervalMonths の anchorDay) で作成
/// 4. 月末日を超える場合は月末日にフォールバック (例: 1/31 + 1ヶ月 → 2/28 or 2/29)
/// 5. 過去日が複数月分溜まっていた場合はループ処理 (最大 100 回まで)
///
/// 毎週の予定 (recurringWeekdays あり) は 2〜5 を行わず、`advanceWeekly` で日付だけを進める。
enum RecurringScheduler {

    static let bgTaskIdentifier = "com.natomi.Pushly.recurringRefresh"
    private static let maxIterations = 100

    /// 定期予定を処理。期日が過ぎたものを順次「完了→次回作成」に変換する。
    @MainActor
    static func processRecurringEvents(context: ModelContext) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)

        var iterations = 0
        while iterations < maxIterations {
            let descriptor = FetchDescriptor<Event>(
                predicate: #Predicate { $0.statusRaw == "recurring" }
            )
            guard let recurringEvents = try? context.fetch(descriptor) else { break }

            // 当日に advance すると、その日の通知発火時刻より前の起動/復帰で
            // 現サイクルの通知候補が消える。予定日の翌日以降にだけ次回へ進める。
            let due = recurringEvents.filter { cal.startOfDay(for: $0.scheduledDate) < today }
            if due.isEmpty { break }

            for event in due {
                if let weekdays = event.recurringWeekdays {
                    advanceWeekly(event: event, weekdays: weekdays, today: today, context: context)
                } else {
                    advance(event: event, context: context)
                }
            }
            try? context.save()
            iterations += 1
        }

        #if DEBUG
        if iterations > 0 {
            print("[Pushly] RecurringScheduler: processed \(iterations) iteration(s)")
        }
        #endif

        WidgetDataWriter.updateSnapshot(context: context)

        // データ遷移後、通知を一括で再登録する（単発・定期先読み・経過すべてを reconcile）。
        Task { await NotificationPlanner.rebuild(context: context) }
    }

    /// 1件の .recurring を「完了 + 次回作成」に進める。
    @MainActor
    private static func advance(event: Event, context: ModelContext) {
        let originalDate = event.scheduledDate

        // 既にこのイベントを advance 済みかチェック。
        // 既に successor (recurringSourceID == event.id の .recurring) があれば、
        // 二重作成を防ぐためローカルの event だけ .completed にして終了。
        if hasSuccessorRecurring(for: event, in: context) {
            #if DEBUG
            // 予定名は個人情報なので出さず、ID の先頭だけで追跡する
            print("[Pushly] RecurringScheduler: skip duplicate advance for \(event.id.uuidString.prefix(8)) (successor exists)")
            #endif
            event.status = .completed
            event.completedAt = originalDate
            return
        }

        // 1. 元 Event は完了扱いにして履歴へ
        event.status = .completed
        event.completedAt = originalDate

        // 2. 次回発生日を計算
        guard let intervalMonths = event.recurringIntervalMonths,
              let anchorDay = event.recurringAnchorDay else { return }

        let nextDate = nextOccurrenceDate(
            from: originalDate,
            intervalMonths: intervalMonths,
            anchorDay: anchorDay,
            hour: event.notifyHour,
            minute: event.notifyMinute
        )

        // 3. 同設定で新 .recurring Event を作成
        let next = Event(name: event.name, category: event.category, scheduledDate: nextDate)
        next.status = .recurring
        next.memo = event.memo
        next.urlString = event.urlString
        next.amount = event.amount
        next.notifyHour = event.notifyHour
        next.notifyMinute = event.notifyMinute
        next.recurringIntervalMonths = intervalMonths
        next.recurringAnchorDay = anchorDay
        next.recurringSourceID = event.id // 直前のサイクルへのリンク
        next.seriesID = event.seriesID    // シリーズの同一性を継承
        next.setImages(event.allImages)
        context.insert(next)

        // 4. 通知ルールをコピー
        if let rules = event.notificationRules {
            for rule in rules {
                let copy = NotificationRule(
                    timing: rule.timing,
                    message: rule.message,
                    customDaysBefore: rule.customDaysBefore
                )
                copy.isEnabled = rule.isEnabled
                copy.event = next
                context.insert(copy)
            }
        }
        // 通知登録は processRecurringEvents 末尾の NotificationPlanner.rebuild が一括で行う。
    }

    /// 毎週の予定を、今日以降でいちばん近い曜日まで進める。
    ///
    /// 月・年単位と違い「完了 + 次回作成」にはせず、同じ Event の日付だけを動かす。
    /// 毎回作り直すと、履歴を残さない設定でも行が増え続け、画像も毎週複製されるため。
    /// 通知は曜日固定のくり返しなので、ここで進めなくても鳴り続ける。
    @MainActor
    static func advanceWeekly(
        event: Event,
        weekdays: WeekdaySet,
        today: Date,
        context: ModelContext,
        calendar: Calendar = .current
    ) {
        guard let nextDate = weekdays.nextOccurrence(
            onOrAfter: today,
            hour: event.notifyHour,
            minute: event.notifyMinute,
            calendar: calendar
        ) else { return }

        if event.weeklyKeepsHistory {
            let passed = weekdays.occurrences(
                from: event.scheduledDate,
                before: today,
                hour: event.notifyHour,
                minute: event.notifyMinute,
                calendar: calendar
            )
            for date in passed {
                insertWeeklyHistory(of: event, on: date, context: context)
            }
        }

        event.scheduledDate = nextDate
    }

    /// 毎週の予定の過ぎた1回分を、完了済みの履歴として残す。
    /// 画像は容量が増え続けるため複製しない。
    @MainActor
    private static func insertWeeklyHistory(of event: Event, on date: Date, context: ModelContext) {
        let record = Event(name: event.name, category: event.category, scheduledDate: date)
        record.status = .completed
        record.completedAt = date
        record.memo = event.memo
        record.urlString = event.urlString
        record.amount = event.amount
        record.notifyHour = event.notifyHour
        record.notifyMinute = event.notifyMinute
        record.recurringWeekdaysRaw = event.recurringWeekdaysRaw
        record.seriesID = event.seriesID
        context.insert(record)
    }

    /// 指定イベントの「後継」になる .recurring が既に存在するか。
    /// 重複した後継定期予定があるケースを検出するために使う。
    @MainActor
    private static func hasSuccessorRecurring(for event: Event, in context: ModelContext) -> Bool {
        let eventID = event.id
        let descriptor = FetchDescriptor<Event>(
            predicate: #Predicate { e in
                e.statusRaw == "recurring" && e.recurringSourceID == eventID
            }
        )
        let count = (try? context.fetch(descriptor).count) ?? 0
        return count > 0
    }

    /// 同名・同カテゴリの .recurring が重複していた場合に1件残して削除する。
    ///
    /// 何らかの理由で同じ定期予定が重複した場合の最終的な「お掃除」役割を担う。
    /// 起動時の3秒遅延ガードと併用して、最終的な「お掃除」役割を担う。
    /// 残すのは scheduledDate が最も早い1件 (= 最新サイクル)。
    @MainActor
    static func deduplicateRecurringEvents(context: ModelContext) {
        let descriptor = FetchDescriptor<Event>(
            predicate: #Predicate { $0.statusRaw == "recurring" }
        )
        guard let recurringEvents = try? context.fetch(descriptor),
              !recurringEvents.isEmpty else { return }

        // seriesID があればそれで、無ければ (name, categoryID) でグルーピング
        var groups: [String: [Event]] = [:]
        for event in recurringEvents {
            let categoryKey = event.category?.id.uuidString ?? "uncat"
            let key = event.seriesID?.uuidString ?? "\(event.name)|\(categoryKey)"
            groups[key, default: []].append(event)
        }

        var didChange = false
        for (_, dupes) in groups where dupes.count > 1 {
            let sorted = dupes.sorted { $0.scheduledDate < $1.scheduledDate }
            // 最も早い scheduledDate を残し、それ以外を削除
            let toDelete = sorted.dropFirst()
            for dup in toDelete {
                context.delete(dup)
                didChange = true
            }
            #if DEBUG
            // 予定名は個人情報なので出さず、件数だけを記録する
            print("[Pushly] dedup recurring: kept 1, removed \(toDelete.count)")
            #endif
        }

        if didChange {
            try? context.save()
            WidgetDataWriter.updateSnapshot(context: context)
            Task { await NotificationPlanner.rebuild(context: context) }
        }
    }

    /// 次回発生日を算出。月末日を超える anchorDay は月末日にフォールバック。
    static func nextOccurrenceDate(
        from base: Date,
        intervalMonths: Int,
        anchorDay: Int,
        hour: Int,
        minute: Int
    ) -> Date {
        let cal = Calendar.current
        guard let advanced = cal.date(byAdding: .month, value: intervalMonths, to: base) else { return base }
        var comps = cal.dateComponents([.year, .month], from: advanced)
        let maxDay = cal.range(of: .day, in: .month, for: advanced)?.count ?? 31
        comps.day = min(anchorDay, maxDay)
        comps.hour = hour
        comps.minute = minute
        return cal.date(from: comps) ?? advanced
    }

    // MARK: - Background Task

    /// アプリ起動時に BGAppRefreshTask のハンドラを登録する。
    static func registerBackgroundTask(container: ModelContainer) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: bgTaskIdentifier, using: nil) { task in
            handleBackgroundRefresh(task: task as! BGAppRefreshTask, container: container)
        }
    }

    /// 次回のバックグラウンド実行をスケジュール (約1日後)。
    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: bgTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60 * 24) // 24時間後以降
        do {
            try BGTaskScheduler.shared.submit(request)
            #if DEBUG
            print("[Pushly] RecurringScheduler: scheduled background refresh")
            #endif
        } catch {
            #if DEBUG
            print("[Pushly] RecurringScheduler: failed to schedule BG task: \(error)")
            #endif
        }
    }

    private static func handleBackgroundRefresh(task: BGAppRefreshTask, container: ModelContainer) {
        // 次回もスケジュール
        scheduleBackgroundRefresh()

        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }

        Task { @MainActor in
            processRecurringEvents(context: container.mainContext)
            task.setTaskCompleted(success: true)
        }
    }
}
