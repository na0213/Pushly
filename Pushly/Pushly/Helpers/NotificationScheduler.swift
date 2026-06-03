import UserNotifications

/// 通知の許可要求と保留件数の確認を担う薄いヘルパー。
///
/// 通知の登録・取り消しは `NotificationPlanner` に一元化されている。
/// このクラスは権限まわりのみを担当する。
@MainActor
final class NotificationScheduler {
    static let shared = NotificationScheduler()
    private let center = UNUserNotificationCenter.current()

    private init() {}

    // MARK: - Authorization

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    // MARK: - Pending Count

    func currentPendingCount() async -> Int {
        await center.pendingNotificationRequests().count
    }
}
