import SwiftUI
import SwiftData

struct CategoryManagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var newName = ""
    @State private var selectedHex = CATEGORY_COLOR_PALETTE[0]
    @State private var categoryToDelete: Category?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(categories) { category in
                        categoryRow(category)
                    }
                    .onMove(perform: moveCategories)
                } header: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("カテゴリ一覧")
                        Text("表示アイコンで表示を切り替え、長押しドラッグで並べ替えができます。使用中のカテゴリは削除できません。")
                            .font(.caption)
                            .foregroundStyle(Palette.inkFaint)
                            .textCase(nil)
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
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
            }
            .alert("このカテゴリを削除しますか？", isPresented: deleteAlertBinding) {
                Button("削除", role: .destructive) {
                    if let cat = categoryToDelete {
                        modelContext.delete(cat)
                        try? modelContext.save()
                    }
                    categoryToDelete = nil
                }
                Button("キャンセル", role: .cancel) {
                    categoryToDelete = nil
                }
            } message: {
                Text("このカテゴリを使用している予定のカテゴリは未設定になります。完全に削除されて復元できません。")
            }
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { categoryToDelete != nil },
            set: { if !$0 { categoryToDelete = nil } }
        )
    }

    private func categoryRow(_ category: Category) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(categoryColor(from: category.hexColor))
                .frame(width: 12, height: 12)

            Text(category.name)
                .foregroundStyle(category.isHidden ? Palette.inkFaint : Palette.ink)

            Spacer()

            Button {
                withAnimation { category.isHidden.toggle() }
                try? modelContext.save()
            } label: {
                Image(systemName: category.isHidden ? "eye.slash" : "eye")
                    .font(.system(size: 14))
                    .foregroundStyle(category.isHidden ? Palette.inkFaint : Palette.inkSoft)
            }
            .buttonStyle(.plain)

            if usageCount(for: category) == 0 {
                Button {
                    categoryToDelete = category
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14))
                        .foregroundStyle(.red.opacity(0.8))
                }
                .buttonStyle(.plain)
            } else {
                // 使用中のカテゴリはスペース確保のためにダミーを表示（または非表示）
                Image(systemName: "trash")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.inkFaint.opacity(0.25))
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
        try? modelContext.save()
        newName = ""
        selectedHex = CATEGORY_COLOR_PALETTE[0]
    }

    private func moveCategories(from source: IndexSet, to destination: Int) {
        var ordered = categories.map { $0 }
        ordered.move(fromOffsets: source, toOffset: destination)
        for (i, cat) in ordered.enumerated() {
            cat.sortOrder = i
        }
        try? modelContext.save()
    }

    private func usageCount(for category: Category) -> Int {
        category.events?.count ?? 0
    }
}
