import Foundation
import SwiftData

enum EventStatus: String, Codable {
    case scheduled, completed, reminder, recurring
    // .reminder は v0.6 で廃止予定。マイグレーションで削除される。
    // .recurring は v0.6 で新規追加。定期予定の自動繰り返しテンプレート。
}

@Model
final class Event {
    var id: UUID = UUID()
    var name: String = ""
    var scheduledDate: Date = Date.now
    var memo: String = ""
    var urlString: String = ""
    var amount: Decimal?
    var statusRaw: String = EventStatus.scheduled.rawValue
    var completedAt: Date?
    var notifyHour: Int = 9
    var notifyMinute: Int = 0
    var pendingNotificationIDs: [String] = []
    var reminderIntervalMonths: Int?
    var lastCompletedDate: Date?

    // MARK: - v0.6 定期予定 (recurring)
    /// 周期（月単位）。.recurring の Event だけ意味を持つ
    var recurringIntervalMonths: Int?
    /// 毎サイクル何日に発生させるか（月末超は月末日にフォールバック）
    var recurringAnchorDay: Int?
    /// この .scheduled 予定を生成した .recurring の Event ID（重複作成防止）
    var recurringSourceID: UUID?

    // MARK: - 毎週の定期予定
    /// 毎週くり返す曜日（`WeekdaySet.rawValue`）。nil なら月・年単位の定期予定。
    /// 設定時は recurringIntervalMonths / recurringAnchorDay を nil にして使い分ける。
    var recurringWeekdaysRaw: Int?
    /// 毎週の予定で、過ぎた回を履歴に残すか
    var weeklyKeepsHistory: Bool = false

    /// 定期シリーズの安定した同一性。
    /// 同じシリーズ（過去の完了・現在の定期・次回予定）が全サイクルで共有する。
    /// これにより予定名を変更しても履歴が分裂しない。
    /// 単発予定（非シリーズ）は nil のままで、履歴は従来どおり名前でグループ化される。
    var seriesID: UUID?

    // MARK: - v0.6 経過通知 (elapsed notification)
    /// 「前回から○ヶ月が経ちました」通知の発火日時。1回限り発火
    var elapsedNotificationFireDate: Date?

    @Attribute(.externalStorage)
    var imageData: Data?

    @Attribute(.externalStorage)
    var imageData2: Data?

    @Attribute(.externalStorage)
    var imageData3: Data?

    @Attribute(.externalStorage)
    var imageData4: Data?

    @Attribute(.externalStorage)
    var imageData5: Data?

    /// 1 イベントあたりに保存できる画像の最大枚数（スロット数と一致させる）
    static let maxImageSlots = 5

    /// 全画像をスロット順で配列化（nil は除外）
    var allImages: [Data] {
        [imageData, imageData2, imageData3, imageData4, imageData5].compactMap { $0 }
    }

    /// 配列を画像スロットに書き戻す（上限を超えた分は切り捨て）
    func setImages(_ images: [Data]) {
        let slots = Array(images.prefix(Self.maxImageSlots))
        imageData = slots.count > 0 ? slots[0] : nil
        imageData2 = slots.count > 1 ? slots[1] : nil
        imageData3 = slots.count > 2 ? slots[2] : nil
        imageData4 = slots.count > 3 ? slots[3] : nil
        imageData5 = slots.count > 4 ? slots[4] : nil
    }

    /// 作成・編集画面で選んだ画像を反映する。
    ///
    /// Premium が無いときは画像に触れない（増やせないが、消しもしない）。
    /// 機種変更でバックアップから復元した直後など、購入済みでも Premium がまだ
    /// 反映されていないことがあり、そこで空に書き換えると画像が失われるため。
    func applyEditedImages(_ images: [Data], isPremium: Bool) {
        guard isPremium else { return }
        setImages(images)
    }

    var category: Category?
    var template: Template?

    @Relationship(deleteRule: .cascade, inverse: \NotificationRule.event)
    var notificationRules: [NotificationRule]?

    var status: EventStatus {
        get { EventStatus(rawValue: statusRaw) ?? .scheduled }
        set { statusRaw = newValue.rawValue }
    }

    /// 毎週くり返す曜日。1つも選ばれていなければ nil（＝毎週の予定ではない）。
    var recurringWeekdays: WeekdaySet? {
        get {
            guard let raw = recurringWeekdaysRaw else { return nil }
            let set = WeekdaySet(rawValue: raw)
            return set.isEmpty ? nil : set
        }
        set {
            if let newValue, !newValue.isEmpty {
                recurringWeekdaysRaw = newValue.rawValue
            } else {
                recurringWeekdaysRaw = nil
            }
        }
    }

    init(name: String, category: Category?, scheduledDate: Date) {
        self.id = UUID()
        self.name = name
        self.category = category
        self.scheduledDate = scheduledDate
    }
}
