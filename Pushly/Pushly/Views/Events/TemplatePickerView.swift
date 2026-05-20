import SwiftUI
import SwiftData

struct TemplatePickerView: View {
    @Query(
        filter: #Predicate<Template> { !$0.isOneShot && !$0.isArchived },
        sort: \Template.sortOrder
    )
    private var templates: [Template]

    var onSelectTemplate: ((UUID) -> Void)?

    var body: some View {
        ZStack {
            AppBackground()

            if templates.isEmpty {
                VStack(spacing: 8) {
                    Text("先にテンプレートを作成してください")
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkSoft)
                }
            } else {
                List {
                    Section {
                        Text("どのテンプレートを使いますか？")
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSoft)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }

                    ForEach(templates) { template in
                        Button {
                            onSelectTemplate?(template.id)
                        } label: {
                            HStack {
                                TemplateRowView(template: template)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(Palette.inkFaint)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle("テンプレートを選択")
    }
}
