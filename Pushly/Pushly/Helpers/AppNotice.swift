import Foundation

/// お知らせの中の1項目。
struct AppNoticeItem: Hashable {
    /// SF Symbols の名前
    let icon: String
    let title: String
    let body: String
}

/// アプリ内のお知らせ。アップデート後に1回だけ表示し、設定 > お知らせ で読み返せる。
struct AppNotice: Identifiable, Hashable {
    /// このお知らせを出し始めるアプリのバージョン（CFBundleShortVersionString）
    let version: String
    let title: String
    /// タイトルの下に添える一言（お礼など）。無ければ出さない。
    var lead: String? = nil
    let items: [AppNoticeItem]

    var id: String { version }
}

/// お知らせの文章。新しいものを先頭に足す。
///
/// お知らせを出すのは大きな変更のときだけ。小さな修正の版では何も足さなければ出ない。
/// 通信はしない（文章はアプリに入れて届ける）。アプリの提供を終えるときも、
/// 最後の版にここへお知らせを1つ足して知らせる。
enum AppNotices {
    static let all: [AppNotice] = [
        AppNotice(
            version: "1.3",
            title: "Pushly が新しくなりました",
            lead: "いつも Pushly をお使いいただき、ありがとうございます。いただいたご要望をもとに、新しい機能を加えました。",
            items: [
                AppNoticeItem(
                    icon: "arrow.triangle.2.circlepath",
                    title: "毎週の定期予定",
                    body: "曜日を選んで、毎週くり返せます。曜日は複数選べます。"
                ),
                AppNoticeItem(
                    icon: "questionmark.circle",
                    title: "困ったときは",
                    body: "よくあるご質問への答えを、設定にまとめました。"
                ),
                AppNoticeItem(
                    icon: "wrench.and.screwdriver",
                    title: "不具合の修正",
                    body: "履歴の削除や画像まわりの不具合を直しました。"
                ),
            ]
        ),
    ]
}

/// お知らせを出すかどうかの判定と、既読の記録。
///
/// 既読は「最後に見たお知らせのバージョン」1つだけで持つ。
/// 新しく入れた人には今の版までのお知らせを既読扱いにして、次のアップデートから出す。
enum AppNoticeGate {
    static let lastSeenVersionKey = "lastSeenNoticeVersion"
    /// 公開前（2026-05-27）から全バージョンが起動時に書いている記録。あれば以前の版を使っていた人。
    static let legacyLaunchMarkerKey = "didMigrateNotificationRulesToEvents"

    static var currentAppVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    /// 起動の最初に1回呼ぶ。新しく入れた人かどうかをここで決める。
    ///
    /// 起動時のデータ移行が `legacyLaunchMarkerKey` を書く前に呼ぶこと。
    /// 書かれた後だと、新しく入れた人も以前の版を使っていた人に見えてしまう。
    static func prepareOnLaunch(defaults: UserDefaults = .standard, currentVersion: String = currentAppVersion) {
        guard defaults.string(forKey: lastSeenVersionKey) == nil else { return }
        if !defaults.bool(forKey: legacyLaunchMarkerKey) {
            defaults.set(currentVersion, forKey: lastSeenVersionKey)
        }
    }

    /// 今出すお知らせ。まだ見ていないもののうち、今の版までで最新の1つだけを返す。
    static func noticeToShow(
        defaults: UserDefaults = .standard,
        currentVersion: String = currentAppVersion,
        notices: [AppNotice] = AppNotices.all
    ) -> AppNotice? {
        let lastSeen = defaults.string(forKey: lastSeenVersionKey) ?? "0"
        return notices
            .filter { isVersion(lastSeen, olderThan: $0.version) && !isVersion(currentVersion, olderThan: $0.version) }
            .max { isVersion($0.version, olderThan: $1.version) }
    }

    /// 表示したら呼ぶ。これより古いお知らせも、まとめて既読になる。
    static func markSeen(_ notice: AppNotice, defaults: UserDefaults = .standard) {
        defaults.set(notice.version, forKey: lastSeenVersionKey)
    }

    /// "1.9" と "1.10" のように、区切りごとに数字として比べる。足りない桁は 0 とみなす。
    static func isVersion(_ lhs: String, olderThan rhs: String) -> Bool {
        let left = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let right = rhs.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(left.count, right.count) {
            let l = index < left.count ? left[index] : 0
            let r = index < right.count ? right[index] : 0
            if l != r { return l < r }
        }
        return false
    }
}
