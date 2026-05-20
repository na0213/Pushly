import SwiftUI
import SwiftData

struct ArchivedTemplatesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<Template> { !$0.isOneShot && $0.isArchived },
        sort: \Template.sortOrder
    )
    private var templates: [Template]

    @State private var templateToDelete: Template?

    var body: some View {
        ZStack {
            AppBackground()

            if templates.isEmpty {
                Text("アーカイブされたテンプレートはありません")
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSoft)
            } else {
                List {
                    Section {
                        Text("アーカイブされたテンプレートは新規予定作成時には表示されません。")
                            .font(.footnote)
                            .foregroundStyle(Palette.inkSoft)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }

                    ForEach(templates) { template in
                        TemplateRowView(template: template)
                            .opacity(0.5)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    templateToDelete = template
                                } label: {
                                    Label("削除", systemImage: "trash")
                                }

                                Button {
                                    template.isArchived = false
                                } label: {
                                    Label("復元", systemImage: "arrow.uturn.backward")
                                }
                                .tint(.green)
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle("アーカイブ済み")
        .alert("完全に削除しますか？", isPresented: deleteAlertBinding) {
            Button("削除", role: .destructive) {
                if let template = templateToDelete {
                    modelContext.delete(template)
                }
                templateToDelete = nil
            }
            Button("キャンセル", role: .cancel) {
                templateToDelete = nil
            }
        } message: {
            Text("このテンプレートに紐づく全ての履歴も削除されます。")
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { templateToDelete != nil },
            set: { if !$0 { templateToDelete = nil } }
        )
    }
}
