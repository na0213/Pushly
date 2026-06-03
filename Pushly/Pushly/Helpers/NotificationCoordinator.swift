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
@MainActor
@Observable
final class NotificationCoordinator: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationCoordinator()

    /// 通知タップで開くイベントID。RootView が監視。
    var pendingEventID: UUID?

    private override init() {
        super.init()
    }

    /// フォアグラウンドでも通知を表示
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        return [.banner, .sound, .badge]
    }

    /// 通知タップ時の処理
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let eventIDString = userInfo["eventID"] as? String,
              let eventID = UUID(uuidString: eventIDString) else { return }

        await MainActor.run {
            self.pendingEventID = eventID
        }
    }
}
