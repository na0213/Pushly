import SwiftUI
import SwiftData

struct TemplatesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<Template> { !$0.isOneShot && !$0.isArchived },
        sort: \Template.sortOrder
    )
    private var templates: [Template]

    @State private var showNewTemplate = false
    @State private var showCategoryManager = false
    @State private var templateToDelete: Template?
    @State private var isReordering = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                if templates.isEmpty {
                    VStack(spacing: 0) {
                        header
                        description

                        VStack(spacing: 8) {
                            Spacer()
                            Text("テンプレートを作成しましょう")
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .foregroundStyle(Palette.ink)
                            Text("免許更新、健康診断など")
                                .font(.system(size: 14))
                                .foregroundStyle(Palette.inkSoft)
                            Spacer()
                        }

                        footerLinks
                    }
                } else {
                    VStack(spacing: 0) {
                        header
                        description
                        templateList
                        footerLinks
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showNewTemplate) {
                TemplateEditorView()
            }
            .sheet(isPresented: $showCategoryManager) {
                CategoryManagerView()
            }
            .alert("完全に削除しますか？", isPresented: deleteAlertBinding) {
                Button("削除", role: .destructive) {
                    if let template = templateToDelete {
                        for event in template.events ?? [] {
                            NotificationScheduler.shared.cancelNotifications(for: event)
                        }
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
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { templateToDelete != nil },
            set: { if !$0 { templateToDelete = nil } }
        )
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            Text("テンプレート")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)

            Spacer()

            Button {
                showNewTemplate = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Palette.ink)
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var description: some View {
        HStack(alignment: .top) {
            Text("繰り返し発生する予定の通知設定を保存できます。テンプレートから予定を作ると、毎回の通知設定が不要になります。")
                .font(.system(size: 13))
                .foregroundStyle(Palette.inkSoft)

            if !templates.isEmpty {
                Spacer(minLength: 8)

                Button {
                    withAnimation { isReordering.toggle() }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 14))
                        .foregroundStyle(isReordering ? .white : Palette.inkSoft)
                        .frame(width: 32, height: 32)
                        .background(isReordering ? Palette.ink : Palette.surface)
                        .clipShape(Circle())
                        .shadow(color: Palette.ink.opacity(0.08), radius: 4, x: 0, y: 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }

    // MARK: - Template List

    private var templateList: some View {
        List {
            ForEach(templates) { template in
                ZStack {
                    NavigationLink {
                        TemplateEditorView(template: template)
                    } label: {
                        EmptyView()
                    }
                    .opacity(0)

                    TemplateCardLabel(template: template)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        templateToDelete = template
                    } label: {
                        Label("削除", systemImage: "trash")
                    }

                    Button {
                        template.isArchived = true
                    } label: {
                        Label("アーカイブ", systemImage: "archivebox")
                    }
                    .tint(.gray)
                }
            }
            .onMove(perform: moveTemplates)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, isReordering ? .constant(.active) : .constant(.inactive))
    }

    private func moveTemplates(from source: IndexSet, to destination: Int) {
        var ordered = templates.map { $0 }
        ordered.move(fromOffsets: source, toOffset: destination)
        for (i, t) in ordered.enumerated() {
            t.sortOrder = i
        }
    }

    // MARK: - Footer

    private var footerLinks: some View {
        VStack(spacing: 16) {
            Divider()
                .padding(.horizontal, 20)

            HStack(spacing: 24) {
                Button {
                    showCategoryManager = true
                } label: {
                    Label("カテゴリ管理", systemImage: "tag")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.inkSoft)
                }

                NavigationLink {
                    ArchivedTemplatesView()
                } label: {
                    Label("アーカイブ", systemImage: "archivebox")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.inkSoft)
                }

                Spacer()
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 20)
        .padding(.bottom, 32)
    }
}

// MARK: - TemplateCardLabel (card style matching EventCardView)

struct TemplateCardLabel: View {
    let template: Template

    private var accentColor: Color {
        categoryColor(from: template.category?.hexColor ?? "#888888")
    }

    private var enabledRuleCount: Int {
        template.notificationRules?.filter(\.isEnabled).count ?? 0
    }

    var body: some View {
        HStack(alignment: .center) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accentColor)
                    .frame(width: 3, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    if let categoryName = template.category?.name {
                        Text(categoryName)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Palette.inkFaint)
                            .textCase(.uppercase)
                    }
                    Text(template.name)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                }
            }

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "bell.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.inkFaint)
                Text("\(enabledRuleCount)")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.inkFaint)
                .padding(.leading, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }
}

// MARK: - TemplateRowView (used by TemplatePickerView and ArchivedTemplatesView)

struct TemplateRowView: View {
    let template: Template

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(categoryColor(from: template.category?.hexColor ?? "#888888"))
                .frame(width: 3, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                if let categoryName = template.category?.name {
                    Text(categoryName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.inkFaint)
                        .textCase(.uppercase)
                }
                Text(template.name)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                Text("\(enabledRuleCount)件の通知")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(.vertical, 12)
    }

    private var enabledRuleCount: Int {
        template.notificationRules?.filter(\.isEnabled).count ?? 0
    }
}
