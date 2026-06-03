import Foundation
import UserNotifications
import Observation

/// 通知タップ時のルーティングを担う。
///
/// - フォアグラウンドで通知を受信したら、バナー + サウンドで表示
/// - ユーザーが通知をタップしたら、`pendingEventID` にイベントIDをセット
/// - RootView がこの値を監視し、該当イベントの詳細をモーダルで開く
///
/// 通知の `userInfo` に `eventID` が含まれていれば、種類によらず開く（経過通知/通常通知）。
///
/// 重要: デリゲートは **完了ハンドラ版**で実装する。
/// async 版で実装すると、メソッドがバックグラウンド(cooperative)スレッドで完了し、
/// それを await していた UIKit 側の後続処理（スナップショット/状態復元）が
/// メインスレッド外で走ってアサーション失敗→クラッシュする事象があったため。
@MainActor
@Observable
final class NotificationCoordinator: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationCoordinator()

    /// 通知タップで開くイベントID。RootView が監視。
    var pendingEventID: UUID?

    private override init() {
        super.init()
    }

    /// フォアグラウンドでも通知を表示（完了ハンドラ版）
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }

    /// 通知タップ時の処理（完了ハンドラ版）
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let eventID = (userInfo["eventID"] as? String).flatMap { UUID(uuidString: $0) }

        // eventID の反映は必ずメインアクターで行う。
        if let eventID {
            Task { @MainActor in
                self.pendingEventID = eventID
            }
        }

        // システムへは即座に完了通知（メインスレッドの継続に巻き込まれないよう同期的に呼ぶ）。
        completionHandler()
    }
}
