import SwiftUI
import SwiftData

struct CategoryManagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var newName = ""
    @State private var selectedHex = CATEGORY_COLOR_PALETTE[0]
    @State private var categoryToDelete: Category?
    @State private var isReordering = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(categories) { category in
                        categoryRow(category)
                    }
                    .onMove(perform: moveCategories)
                } header: {
                    Text("カテゴリ一覧")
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
            .environment(\.editMode, isReordering ? .constant(.active) : .constant(.inactive))
            .navigationTitle("カテゴリ管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation { isReordering.toggle() }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 13))
                            .foregroundStyle(isReordering ? Palette.ink : Palette.inkSoft)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
            .alert("このカテゴリを削除しますか？", isPresented: deleteAlertBinding) {
                Button("削除", role: .destructive) {
                    if let cat = categoryToDelete {
                        modelContext.delete(cat)
                    }
                    categoryToDelete = nil
                }
                Button("キャンセル", role: .cancel) {
                    categoryToDelete = nil
                }
            } message: {
                Text("カテゴリを使用しているテンプレートや予定のカテゴリは未設定になります。")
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
            } label: {
                Image(systemName: category.isHidden ? "eye.slash" : "eye")
                    .font(.system(size: 14))
                    .foregroundStyle(category.isHidden ? Palette.inkFaint : Palette.inkSoft)
            }
            .buttonStyle(.plain)

            Text("\(usageCount(for: category))件")
                .font(.footnote)
                .foregroundStyle(Palette.inkSoft)
        }
        .swipeActions(edge: .trailing) {
            if usageCount(for: category) == 0 {
                Button(role: .destructive) {
                    categoryToDelete = category
                } label: {
                    Label("削除", systemImage: "trash")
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

    private func moveCategories(from source: IndexSet, to destination: Int) {
        var ordered = categories.map { $0 }
        ordered.move(fromOffsets: source, toOffset: destination)
        for (i, cat) in ordered.enumerated() {
            cat.sortOrder = i
        }
    }

    private func usageCount(for category: Category) -> Int {
        let templateCount = category.templates?.count ?? 0
        let eventCount = category.events?.count ?? 0
        return templateCount + eventCount
    }
}
