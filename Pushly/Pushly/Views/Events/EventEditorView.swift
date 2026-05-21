import SwiftUI
import SwiftData

struct EventEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let template: Template
    var onSaved: (() -> Void)?

    private let editingEvent: Event?

    @State private var scheduledDate: Date
    @State private var memo: String
    @State private var urlString: String
    @State private var amountText: String

    private var isEditing: Bool { editingEvent != nil }

    init(template: Template, suggestedDate: Date? = nil, onSaved: (() -> Void)? = nil) {
        self.template = template
        self.editingEvent = nil
        self.onSaved = onSaved
        _scheduledDate = State(initialValue: suggestedDate ?? Calendar.current.date(byAdding: .day, value: 30, to: .now)!)
        _memo = State(initialValue: "")
        _urlString = State(initialValue: "")
        _amountText = State(initialValue: "")
    }

    init(event: Event, onSaved: (() -> Void)? = nil) {
        self.template = event.template!
        self.editingEvent = event
        self.onSaved = onSaved
        _scheduledDate = State(initialValue: event.scheduledDate)
        _memo = State(initialValue: event.memo)
        _urlString = State(initialValue: event.urlString)
        let amtStr: String
        if let amount = event.amount, amount > 0 {
            amtStr = "\(amount as NSDecimalNumber)"
        } else {
            amtStr = ""
        }
        _amountText = State(initialValue: amtStr)
    }

    var body: some View {
        Form {
            header

            Section("予定日") {
                DatePicker("予定日", selection: $scheduledDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
            }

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

            notificationPreview

            Section {
                Button {
                    Task { await save() }
                } label: {
                    Text(isEditing ? "変更を保存" : "予定を作成")
                        .frame(maxWidth: .infinity)
                        .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.ink)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                Spacer().frame(height: 60)
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle(isEditing ? "予定の編集" : "予定の作成")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Header

    private var header: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                if let categoryName = template.category?.name {
                    Text(categoryName)
                        .font(.eyebrow)
                        .foregroundStyle(Palette.inkFaint)
                        .textCase(.uppercase)
                }
                Text(template.name)
                    .font(.displayLg)
                    .foregroundStyle(Palette.ink)
            }
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Notification Preview

    private var notificationPreview: some View {
        let enabledRules = (template.notificationRules ?? []).filter(\.isEnabled)

        return Group {
            if !enabledRules.isEmpty {
                Section("通知設定") {
                    ForEach(enabledRules, id: \.id) { rule in
                        HStack {
                            Image(systemName: "bell.fill")
                                .font(.caption)
                                .foregroundStyle(Palette.inkFaint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.timing.label)
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.ink)
                                if !rule.message.isEmpty {
                                    Text(rule.message)
                                        .font(.caption)
                                        .foregroundStyle(Palette.inkSoft)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Save

    private func save() async {
        let amount: Decimal? = if let value = Int(amountText), value > 0 {
            Decimal(value)
        } else {
            nil
        }

        if let event = editingEvent {
            event.scheduledDate = scheduledDate
            event.memo = memo
            event.urlString = urlString
            event.amount = amount
            try? modelContext.save()

            await NotificationScheduler.shared.scheduleNotifications(for: event, context: modelContext)
        } else {
            let event = Event(
                name: template.name,
                category: template.category,
                scheduledDate: scheduledDate,
                template: template
            )
            event.memo = memo
            event.urlString = urlString
            event.amount = amount

            modelContext.insert(event)
            try? modelContext.save()

            await NotificationScheduler.shared.scheduleNotifications(for: event, context: modelContext)
        }

        onSaved?()
        dismiss()
    }
}
