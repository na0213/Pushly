import SwiftUI
import SwiftData

struct TemplateEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(
        filter: #Predicate<Template> { !$0.isOneShot && !$0.isArchived },
        sort: \Template.sortOrder
    )
    private var allTemplates: [Template]

    private let templateID: UUID?

    @State private var name: String
    @State private var selectedCategoryID: UUID?
    @State private var ruleStates: [NotificationTiming: RuleState]
    @State private var notifyTime: Date
    @State private var showCategoryManager = false

    private var isNew: Bool { templateID == nil }

    private var selectedCategory: Category? {
        guard let id = selectedCategoryID else { return nil }
        return categories.first { $0.id == id }
    }

    init(template: Template? = nil) {
        self.templateID = template?.id
        _name = State(initialValue: template?.name ?? "")
        _selectedCategoryID = State(initialValue: template?.category?.id)

        let h = template?.notifyHour ?? 9
        let m = template?.notifyMinute ?? 0
        _notifyTime = State(initialValue: Calendar.current.date(from: DateComponents(hour: h, minute: m)) ?? Date())

        if let template {
            var states: [NotificationTiming: RuleState] = [:]
            for timing in NotificationTiming.allCases {
                if let rule = template.notificationRules?.first(where: { $0.timing == timing }) {
                    states[timing] = RuleState(
                        isOn: true,
                        message: rule.message,
                        customDays: rule.customDaysBefore ?? 3
                    )
                } else {
                    states[timing] = RuleState(isOn: false, message: defaultNotificationMessage(for: timing), customDays: 3)
                }
            }
            _ruleStates = State(initialValue: states)
        } else {
            _ruleStates = State(initialValue: defaultRuleStates())
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && selectedCategoryID != nil
    }

    var body: some View {
        let content = formContent
        if isNew {
            NavigationStack { content }
        } else {
            content
        }
    }

    private var formContent: some View {
        Form {
            Section {
                Text(isNew ? "新規テンプレート" : "テンプレート編集")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            Section("予定名") {
                TextField("例: 免許更新", text: $name)
            }

            Section("カテゴリ") {
                categoryChips
            }

            Section("通知タイミング") {
                ForEach(NotificationTiming.allCases, id: \.self) { timing in
                    timingRow(timing)
                }
            }

            Section("通知時刻") {
                DatePicker(
                    "通知を届ける時刻",
                    selection: $notifyTime,
                    displayedComponents: .hourAndMinute
                )
            }

            Section {
                HStack(spacing: 16) {
                    Button {
                        dismiss()
                    } label: {
                        Text("キャンセル")
                            .font(.system(size: 16))
                            .foregroundStyle(Palette.inkSoft)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }

                    Button {
                        save()
                    } label: {
                        Text("保存")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(canSave ? .white : Palette.inkFaint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(canSave ? Palette.ink : Palette.line)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(!canSave)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }

            Section {
                Spacer().frame(height: 60)
            }
            .listRowBackground(Color.clear)
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(isNew ? .visible : .hidden, for: .navigationBar)
        .toolbar {
            if isNew {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
            }
        }
        .sheet(isPresented: $showCategoryManager) {
            CategoryManagerView()
        }
        .interactiveDismissDisabled(isNew)
    }

    // MARK: - Category Chips

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories.filter { !$0.isHidden }) { category in
                    chipButton(
                        label: category.name,
                        color: categoryColor(from: category.hexColor),
                        isSelected: selectedCategoryID == category.id
                    ) {
                        selectedCategoryID = category.id
                    }
                }

                chipButton(label: "+ 追加", color: Palette.inkFaint, isSelected: false) {
                    showCategoryManager = true
                }
            }
            .padding(.vertical, 4)
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    }

    private func chipButton(label: String, color: Color, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? .white : Palette.ink)
                .background(isSelected ? Palette.ink : Palette.surface)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(isSelected ? Color.clear : Palette.lineStrong, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Timing Row

    private func timingRow(_ timing: NotificationTiming) -> some View {
        let binding = Binding(
            get: { ruleStates[timing] ?? RuleState(isOn: false, message: "", customDays: 3) },
            set: { ruleStates[timing] = $0 }
        )

        return VStack(alignment: .leading, spacing: 8) {
            Toggle(timing.label, isOn: binding.isOn)

            if binding.wrappedValue.isOn {
                if timing == .custom {
                    Stepper(
                        "\(binding.wrappedValue.customDays)日前",
                        value: binding.customDays,
                        in: 1...365
                    )
                    .font(.subheadline)
                }

                TextField("通知メッセージ", text: binding.message, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }

    // MARK: - Save

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let category = selectedCategory else { return }

        let comps = Calendar.current.dateComponents([.hour, .minute], from: notifyTime)
        let h = comps.hour ?? 9
        let m = comps.minute ?? 0

        if let templateID, let template = allTemplates.first(where: { $0.id == templateID }) {
            template.name = trimmed
            template.category = category
            template.notifyHour = h
            template.notifyMinute = m

            if let existing = template.notificationRules {
                for rule in existing {
                    modelContext.delete(rule)
                }
            }
            insertRules(for: template)
        } else {
            let maxSort = allTemplates.map(\.sortOrder).max() ?? -1
            let newTemplate = Template(name: trimmed, category: category)
            newTemplate.sortOrder = maxSort + 1
            newTemplate.notifyHour = h
            newTemplate.notifyMinute = m
            modelContext.insert(newTemplate)
            insertRules(for: newTemplate)
        }

        try? modelContext.save()
        dismiss()
    }

    private func insertRules(for template: Template) {
        for timing in NotificationTiming.allCases {
            guard let state = ruleStates[timing], state.isOn else { continue }
            let rule = NotificationRule(
                timing: timing,
                message: state.message,
                customDaysBefore: timing == .custom ? state.customDays : nil
            )
            rule.template = template
            modelContext.insert(rule)
        }
    }
}

// MARK: - RuleState

struct RuleState {
    var isOn: Bool
    var message: String
    var customDays: Int
}

func defaultRuleStates() -> [NotificationTiming: RuleState] {
    var states: [NotificationTiming: RuleState] = [:]
    for timing in NotificationTiming.allCases {
        let isOn = timing == .dayBefore || timing == .weekBefore
        states[timing] = RuleState(isOn: isOn, message: defaultNotificationMessage(for: timing), customDays: 3)
    }
    return states
}

func defaultNotificationMessage(for timing: NotificationTiming) -> String {
    switch timing {
    case .sameDay:     "今日が予定日です"
    case .dayBefore:   "明日が予定日です"
    case .weekBefore:  "1週間後に予定があります"
    case .monthBefore: "1ヶ月後に予定があります"
    case .custom:      ""
    }
}
