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
        let schema = Schema([
            Category.self,
            Template.self,
            NotificationRule.self,
            Event.self,
        ])
        let modelConfiguration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            // entitlements で宣言された iCloud コンテナを自動使用（ID をコードに直書きしない）。
            // コンテナの選択・切り替えは Xcode の Signing & Capabilities 側で一元管理する。
            cloudKitDatabase: .automatic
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

                    // 起動時に定期予定を処理する前に、CloudKit 同期を待つ (約3秒)。
                    // 複数端末で同時に処理が走るレース状態を緩和するため。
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
