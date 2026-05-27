//
//  PushlyApp.swift
//  Pushly
//
//  Created by ISHIZAKI NATSUMI on 2026/05/19.
//

import SwiftUI
import SwiftData

@main
struct PushlyApp: App {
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
            cloudKitDatabase: .private("iCloud.com.natomi.Pushly")
        )

        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            seedDefaultCategoriesIfNeeded(context: container.mainContext)
            migrateTemplateRulesToEventsIfNeeded(context: container.mainContext)
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(ThemeStore.shared)
                .task {
                    _ = try? await NotificationScheduler.shared.requestAuthorization()
                    await PremiumStore.shared.loadProduct()
                    await PremiumStore.shared.checkEntitlement()
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
