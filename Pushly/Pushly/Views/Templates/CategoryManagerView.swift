import SwiftUI
import SwiftData

struct CategoryManagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var newName = ""
    @State private var selectedHex = CATEGORY_COLOR_PALETTE[0]

    var body: some View {
        NavigationStack {
            List {
                Section("カテゴリ一覧") {
                    ForEach(categories) { category in
                        HStack {
                            Circle()
                                .fill(categoryColor(from: category.hexColor))
                                .frame(width: 12, height: 12)
                            Text(category.name)
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            Text("\(usageCount(for: category))件")
                                .font(.footnote)
                                .foregroundStyle(Palette.inkSoft)
                            if usageCount(for: category) == 0 {
                                Button("削除", role: .destructive) {
                                    modelContext.delete(category)
                                }
                                .font(.footnote)
                            }
                        }
                    }
                }

                Section("新規カテゴリ") {
                    TextField("カテゴリ名", text: $newName)

                    colorPalette

                    Button("追加") {
                        addCategory()
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("カテゴリ管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
    }

    private var colorPalette: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
            ForEach(CATEGORY_COLOR_PALETTE, id: \.self) { hex in
                Circle()
                    .fill(categoryColor(from: hex))
                    .frame(width: 32, height: 32)
                    .overlay {
                        if hex == selectedHex {
                            Circle()
                                .stroke(.white, lineWidth: 2.5)
                                .frame(width: 24, height: 24)
                        }
                    }
                    .onTapGesture { selectedHex = hex }
            }
        }
        .padding(.vertical, 4)
    }

    private func addCategory() {
        let trimmed = newName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let maxSort = categories.map(\.sortOrder).max() ?? -1
        let category = Category(name: trimmed, hexColor: selectedHex, sortOrder: maxSort + 1)
        modelContext.insert(category)
        newName = ""
        selectedHex = CATEGORY_COLOR_PALETTE[0]
    }

    private func usageCount(for category: Category) -> Int {
        let templateCount = category.templates?.count ?? 0
        let eventCount = category.events?.count ?? 0
        return templateCount + eventCount
    }
}
