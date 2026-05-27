import Foundation
import SwiftData

func seedDefaultCategoriesIfNeeded(context: ModelContext) {
    let descriptor = FetchDescriptor<Category>()
    let count = (try? context.fetchCount(descriptor)) ?? 0
    guard count == 0 else { return }

    let defaults: [(String, String)] = [
        ("健康", "#8aa66a"),
        ("サブスク", "#8d7bc4"),
        ("予約", "#5fa0a8"),
        ("支払い", "#6b8fb8"),
        ("その他", "#a0856e"),
    ]

    for (index, (name, hex)) in defaults.enumerated() {
        context.insert(Category(name: name, hexColor: hex, sortOrder: index))
    }
}
