import Foundation

/// 毎週の予定の履歴で見せる画像。
///
/// 毎週の履歴には画像をコピーしない（同じ画像が毎週増え続け、容量とバックアップが膨らむため）。
/// 代わりに、履歴を開いたときに同じシリーズの定期予定が持つ画像を見せる。
/// 毎週の予定に後から足した画像は、過去の履歴にも出る。毎週の予定を削除すると見えなくなる。
enum WeeklyHistoryImages {
    /// 履歴 `record` に代わりに画像を見せる元の予定。見せない場合は nil。
    ///
    /// 対象は、毎週の予定から作られた履歴で、自分の画像を持たないものだけ。
    /// 月・年の定期予定の履歴は、完了した回がそのまま画像を持っているので対象外。
    static func source(for record: Event, among recurringEvents: [Event]) -> Event? {
        guard record.status == .completed,
              record.recurringWeekdays != nil,
              record.allImages.isEmpty,
              let seriesID = record.seriesID else { return nil }
        return recurringEvents.first { $0.status == .recurring && $0.seriesID == seriesID }
    }
}
