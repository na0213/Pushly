import Foundation
import SwiftData

func migrateTemplateRulesToEventsIfNeeded(context: ModelContext) {
    let key = "didMigrateNotificationRulesToEvents"
    guard !UserDefaults.standard.bool(forKey: key) else { return }
    UserDefaults.standard.set(true, forKey: key)
}
