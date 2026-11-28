import Foundation
import SwiftData
import UserNotifications

/// アプリ全体の通知登録を一元管理するプランナー。
///
/// 従来は Event ごとに個別に通知を登録していたが、以下2つの構造的問題があった:
/// 1. 定期予定が「現在の1サイクル分」しか登録されず、アプリを開かない期間が長いと
///    次サイクルの登録（`RecurringScheduler.advance`）が走らず通知が途切れる。
/// 2. iOS の保留通知 64件上限を誰も管理しておらず、予定が増えると超過分が黙って捨てられる。
///
/// `NotificationPlanner` はこれを解決するため、データ変更やライフサイクルの節目で
/// 全予定から通知候補を再計算し、「発火日が近い順に最大 `maxScheduled` 件」だけを
/// iOS に**全置換**で登録し直す（reconcile 方式）。
/// 定期予定は `recurringLookaheadCycles` サイクル先まで先行登録してランウェイを確保する。
/// 毎週の予定は曜日固定のくり返し通知で登録する（登録経路はこの `rebuild` に一本化したまま）。
@MainActor
enum NotificationPlanner {
    /// iOS の保留通知上限は 64。経過通知などの余地を残して 60 を上限とする。
    static let maxScheduled = 60
    /// 定期予定を何サイクル先まで先読み登録するか。
    static let recurringLookaheadCycles = 6

    private static let center = UNUserNotificationCenter.current()

    // MARK: - Coalescing

    /// 実行中フラグ。連続呼び出しで removeAll→add が交錯しないよう直列化する。
    private static var isRunning = false
    /// 実行中に再要求が来たことを示すフラグ。完了後に1回だけ再実行する。
    private static var needsRerun = false

    // MARK: - 通知候補

    private struct PlannedNotification {
        let id: String
        let fireAt: Date
        let title: String
        let body: String
        let userInfo: [String: String]
        /// 曜日固定でくり返す通知の発火条件。nil なら `fireAt` に1回だけ鳴る。
        var repeating: DateComponents?
    }

    // MARK: - Public

    /// 全予定から通知候補を再計算し、iOS の保留通知を作り直す。
    ///
    /// 連続呼び出しは coalesce され、実行中の要求は完了後に1回だけ再実行される。
    static func rebuild(context: ModelContext) async {
        guard !isRunning else {
            needsRerun = true
            return
        }
        isRunning = true
        defer { isRunning = false }

        repeat {
            needsRerun = false
            await performRebuild(context: context)
        } while needsRerun
    }

    // MARK: - Private

    private static func performRebuild(context: ModelContext) async {
        let now = Date.now
        var candidates: [PlannedNotification] = []

        candidates.append(contentsOf: scheduledCandidates(context: context, now: now))
        candidates.append(contentsOf: recurringCandidates(context: context, now: now))
        candidates.append(contentsOf: elapsedCandidates(context: context, now: now))

        let chosen = candidates
            .filter { $0.fireAt > now }
            .sorted { $0.fireAt < $1.fireAt }
            .prefix(maxScheduled)

        center.removeAllPendingNotificationRequests()

        for plan in chosen {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            content.userInfo = plan.userInfo

            let trigger: UNCalendarNotificationTrigger
            if let repeating = plan.repeating {
                trigger = UNCalendarNotificationTrigger(dateMatching: repeating, repeats: true)
            } else {
                let comps = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute],
                    from: plan.fireAt
                )
                trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            }
            let request = UNNotificationRequest(identifier: plan.id, content: content, trigger: trigger)
            try? await center.add(request)
        }

        #if DEBUG
        print("[Pushly] NotificationPlanner.rebuild: \(candidates.count) candidates → \(chosen.count) scheduled (cap \(maxScheduled))")
        #endif
    }

    // MARK: - 候補生成

    /// 単発予定（.scheduled）の通知候補。
    private static func scheduledCandidates(context: ModelContext, now: Date) -> [PlannedNotification] {
        let descriptor = FetchDescriptor<Event>(
            predicate: #Predicate { $0.statusRaw == "scheduled" }
        )
        guard let events = try? context.fetch(descriptor) else { return [] }

        var result: [PlannedNotification] = []
        for event in events {
            result.append(contentsOf: ruleCandidates(for: event, baseDate: event.scheduledDate, cycleIndex: nil))
        }
        return result
    }

    /// 定期予定（.recurring）の通知候補。現在サイクルから先読みサイクルまで投影する。
    /// 毎週の予定だけは、先読みせず曜日固定のくり返しで登録する。
    private static func recurringCandidates(context: ModelContext, now: Date) -> [PlannedNotification] {
        let descriptor = FetchDescriptor<Event>(
            predicate: #Predicate { $0.statusRaw == "recurring" }
        )
        guard let events = try? context.fetch(descriptor) else { return [] }

        var result: [PlannedNotification] = []
        for event in events {
            if let weekdays = event.recurringWeekdays {
                result.append(contentsOf: weeklyCandidates(for: event, weekdays: weekdays, now: now))
                continue
            }

            guard let interval = event.recurringIntervalMonths,
                  let anchorDay = event.recurringAnchorDay else {
                // 周期情報が無ければ現在サイクルのみ
                result.append(contentsOf: ruleCandidates(for: event, baseDate: event.scheduledDate, cycleIndex: 0))
                continue
            }

            var cycleDate = event.scheduledDate
            for cycle in 0..<recurringLookaheadCycles {
                result.append(contentsOf: ruleCandidates(for: event, baseDate: cycleDate, cycleIndex: cycle))
                cycleDate = RecurringScheduler.nextOccurrenceDate(
                    from: cycleDate,
                    intervalMonths: interval,
                    anchorDay: anchorDay,
                    hour: event.notifyHour,
                    minute: event.notifyMinute
                )
            }
        }
        return result
    }

    /// 毎週の予定の通知候補。
    ///
    /// iOS の曜日くり返し（`repeats: true`）で登録するため、アプリを開かなくても鳴り続け、
    /// 1曜日につき1枠しか使わない。`fireAt` には次に鳴る日時を入れ、
    /// 他の予定と同じ「発火日が近い順」の枠取りに参加させる。
    private static func weeklyCandidates(for event: Event, weekdays: WeekdaySet, now: Date) -> [PlannedNotification] {
        let enabledRules = (event.notificationRules ?? []).filter(\.isEnabled)

        var result: [PlannedNotification] = []
        for rule in enabledRules {
            let slots = weekdays.repeatingComponents(
                daysBefore: rule.timing.daysBefore(custom: rule.customDaysBefore),
                hour: event.notifyHour,
                minute: event.notifyMinute
            )
            for slot in slots {
                guard let fireAt = Calendar.current.nextDate(after: now, matching: slot, matchingPolicy: .nextTime) else {
                    continue
                }
                let slotName = slot.weekday.map(String.init) ?? "daily"
                result.append(PlannedNotification(
                    id: "event-\(event.id)-weekly-\(slotName)-rule-\(rule.id)",
                    fireAt: fireAt,
                    title: "Pushly",
                    body: rule.message.isEmpty ? event.name : rule.message,
                    userInfo: ["eventID": event.id.uuidString, "notificationType": "event"],
                    repeating: slot
                ))
            }
        }
        return result
    }

    /// 経過通知（完了済み Event の elapsedNotificationFireDate）の候補。
    private static func elapsedCandidates(context: ModelContext, now: Date) -> [PlannedNotification] {
        let descriptor = FetchDescriptor<Event>(
            predicate: #Predicate { $0.statusRaw == "completed" }
        )
        guard let events = try? context.fetch(descriptor) else { return [] }

        var result: [PlannedNotification] = []
        for event in events {
            guard let fireAt = event.elapsedNotificationFireDate, fireAt > now else { continue }

            let monthsText: String
            if let completedAt = event.completedAt {
                let cal = Calendar.current
                let comps = cal.dateComponents(
                    [.month],
                    from: cal.startOfDay(for: completedAt),
                    to: cal.startOfDay(for: fireAt)
                )
                monthsText = "\(max(1, comps.month ?? 1))"
            } else {
                monthsText = "○"
            }

            result.append(PlannedNotification(
                id: "elapsed-\(event.id)",
                fireAt: fireAt,
                title: "Pushly",
                body: "\(event.name)：前回から\(monthsText)ヶ月経ちました",
                userInfo: ["eventID": event.id.uuidString, "notificationType": "elapsed"]
            ))
        }
        return result
    }

    /// 1件の Event の通知ルールから、指定基準日の発火候補を生成する。
    /// `cycleIndex` が非 nil の場合は定期予定として ID に cycle を埋め込む。
    private static func ruleCandidates(for event: Event, baseDate: Date, cycleIndex: Int?) -> [PlannedNotification] {
        guard let rules = event.notificationRules else { return [] }
        let enabledRules = rules.filter(\.isEnabled)

        var result: [PlannedNotification] = []
        for rule in enabledRules {
            let daysBefore = rule.timing.daysBefore(custom: rule.customDaysBefore)
            guard let fireDate = Calendar.current.date(byAdding: .day, value: -daysBefore, to: baseDate) else {
                continue
            }
            let fireAt = fireTimeOnDate(fireDate, hour: event.notifyHour, minute: event.notifyMinute)

            let id: String
            if let cycleIndex {
                id = "event-\(event.id)-cycle-\(cycleIndex)-rule-\(rule.id)"
            } else {
                id = "event-\(event.id)-rule-\(rule.id)"
            }

            result.append(PlannedNotification(
                id: id,
                fireAt: fireAt,
                title: "Pushly",
                body: rule.message.isEmpty ? event.name : rule.message,
                userInfo: ["eventID": event.id.uuidString, "notificationType": "event"]
            ))
        }
        return result
    }

    private static func fireTimeOnDate(_ date: Date, hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date
    }
}
