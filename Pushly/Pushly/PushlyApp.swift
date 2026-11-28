//
//  PushlyApp.swift
//  Pushly
//
//  Created by ISHIZAKI NATSUMI on 2026/05/19.
//

import SwiftUI
import SwiftData
import UserNotifications

@main
struct PushlyApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var sharedModelContainer: ModelContainer = {
        // 新しく入れた人かどうかの判定は、下のデータ移行が起動の記録を書く前に行う。
        AppNoticeGate.prepareOnLaunch()

        let schema = Schema([
            Category.self,
            Template.self,
            NotificationRule.self,
            Event.self,
        ])
        let modelConfiguration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false
        )

        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            seedDefaultCategoriesIfNeeded(context: container.mainContext)
            migrateTemplateRulesToEventsIfNeeded(context: container.mainContext)
            deleteReminderEventsIfNeeded(context: container.mainContext)
            backfillSeriesIDsIfNeeded(context: container.mainContext)
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    init() {
        // BGAppRefreshTask ハンドラを起動時に1回だけ登録
        RecurringScheduler.registerBackgroundTask(container: sharedModelContainer)
        // 通知タップのルーティング用 delegate を登録
        UNUserNotificationCenter.current().delegate = NotificationCoordinator.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(ThemeStore.shared)
                .task {
                    _ = try? await NotificationScheduler.shared.requestAuthorization()
                    await PremiumStore.shared.loadProduct()
                    await PremiumStore.shared.checkEntitlement()

                    // 起動直後は SwiftData の初期化と画面描画を優先し、
                    // 少し遅らせて定期予定の処理と通知再登録を行う。
                    try? await Task.sleep(for: .seconds(3))
                    RecurringScheduler.processRecurringEvents(context: sharedModelContainer.mainContext)
                    deduplicateCategories(context: sharedModelContainer.mainContext)
                    // 万一レースが発生して重複した定期予定があれば、ここで掃除する。
                    RecurringScheduler.deduplicateRecurringEvents(context: sharedModelContainer.mainContext)
                    WidgetDataWriter.updateSnapshot(context: sharedModelContainer.mainContext)
                    // 起動時に通知を再登録（許可取得直後・移行直後の初回登録を確実化）。
                    await NotificationPlanner.rebuild(context: sharedModelContainer.mainContext)
                }
        }
        .modelContainer(sharedModelContainer)
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                // フォアグラウンド復帰時にも定期予定を処理
                Task {
                    await PremiumStore.shared.checkEntitlement()
                    // 同期を待つため少し遅延 (短めの3秒)
                    try? await Task.sleep(for: .seconds(3))
                    await MainActor.run {
                        RecurringScheduler.processRecurringEvents(context: sharedModelContainer.mainContext)
                        RecurringScheduler.deduplicateRecurringEvents(context: sharedModelContainer.mainContext)
                    }
                }
            case .background:
                // バックグラウンド移行時に次回更新をスケジュール
                RecurringScheduler.scheduleBackgroundRefresh()
            default:
                break
            }
        }
    }
}
