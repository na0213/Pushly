import SwiftUI
import SwiftData

struct OneShotEventEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    var onSaved: (() -> Void)?

    @State private var name = ""
    @State private var selectedCategory: Category?
    @State private var ruleStates: [NotificationTiming: RuleState]
    @State private var scheduledDate: Date
    @State private var memo = ""
    @State private var urlString = ""
    @State private var amountText = ""
    @State private var notifyTime: Date
    @State private var showCategoryManager = false

    init(onSaved: (() -> Void)? = nil) {
        self.onSaved = onSaved
        _ruleStates = State(initialValue: defaultRuleStates())
        _scheduledDate = State(initialValue: Calendar.current.date(byAdding: .day, value: 7, to: .now)!)
        _notifyTime = State(initialValue: Calendar.current.date(from: DateComponents(hour: 9, minute: 0)) ?? Date())
    }

    private var hasEnabledRule: Bool {
        ruleStates.values.contains { $0.isOn }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
        && selectedCategory != nil
        && hasEnabledRule
    }

    var body: some View {
        Form {
            // 1. Header
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ONE-SHOT")
                        .font(.eyebrow)
                        .foregroundStyle(Palette.inkFaint)
                    Text("単発の予定")
                        .font(.displayLg)
                        .foregroundStyle(Palette.ink)
                }
                .listRowBackground(Color.clear)
            }

            // 2. Name
            Section("予定名") {
                TextField("例: ライブチケット", text: $name)
            }

            // 3. Category
            Section("カテゴリ") {
                categoryChips
            }

            // 4. Notification timing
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

            // 5. Date
            Section("予定日") {
                DatePicker("予定日", selection: $scheduledDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
            }

            // 6. Details
            Section("メモ") {
                TextField("メモを入力", text: $memo, axis: .vertical)
                    .lineLimit(3...6)
            }

            Section("URL") {
                TextField("https://example.com", text: $urlString)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
            }

            Section("金額") {
                HStack {
                    Text("¥")
                        .foregroundStyle(Palette.inkSoft)
                    TextField("0", text: $amountText)
                        .keyboardType(.numberPad)
                }
            }

            // 7. Save
            Section {
                Button { Task { await save() } } label: {
                    Text("予定を作成")
                        .frame(maxWidth: .infinity)
                        .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.ink)
                .disabled(!canSave)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("単発予定の作成")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCategoryManager) {
            CategoryManagerView()
        }
    }

    // MARK: - Category Chips

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories.filter { !$0.isHidden }) { category in
                    let isSelected = selectedCategory?.id == category.id
                    Button {
                        selectedCategory = category
                    } label: {
                        Text(category.name)
                            .font(.system(size: 13, weight: .medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .foregroundStyle(isSelected ? .white : Palette.ink)
                            .background(isSelected ? Palette.ink : Palette.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(isSelected ? Color.clear : Palette.lineStrong, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    showCategoryManager = true
                } label: {
                    Text("+ 追加")
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .foregroundStyle(Palette.ink)
                        .background(Palette.surface)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Palette.lineStrong, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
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

    private func save() async {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let category = selectedCategory else { return }

        let comps = Calendar.current.dateComponents([.hour, .minute], from: notifyTime)
        let template = Template(name: trimmed, category: category, isOneShot: true)
        template.notifyHour = comps.hour ?? 9
        template.notifyMinute = comps.minute ?? 0
        modelContext.insert(template)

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

        let amount: Decimal? = if let value = Int(amountText), value > 0 {
            Decimal(value)
        } else {
            nil
        }

        let event = Event(
            name: trimmed,
            category: category,
            scheduledDate: scheduledDate,
            template: template
        )
        event.memo = memo
        event.urlString = urlString
        event.amount = amount
        modelContext.insert(event)
        try? modelContext.save()

        await NotificationScheduler.shared.scheduleNotifications(for: event, context: modelContext)

        onSaved?()
        dismiss()
    }
}
