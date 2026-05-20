import Foundation
import SwiftData

func seedDefaultCategoriesIfNeeded(context: ModelContext) {
    let descriptor = FetchDescriptor<Category>()
    let count = (try? context.fetchCount(descriptor)) ?? 0
    guard count == 0 else { return }

    let defaults: [(String, String)] = [
        ("免許", "#6b8fb8"),
        ("サブスク", "#8d7bc4"),
        ("健康", "#8aa66a"),
        ("車", "#3d4047"),
        ("その他", "#a0856e"),
    ]

    for (index, (name, hex)) in defaults.enumerated() {
        context.insert(Category(name: name, hexColor: hex, sortOrder: index))
    }
}
