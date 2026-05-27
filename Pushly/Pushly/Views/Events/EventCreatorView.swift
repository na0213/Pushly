import SwiftUI
import SwiftData

enum EventCreatorMode {
    case new
    case edit(Event)
    case copyFrom(Event)
    case fromReminder(Event)
}

struct EventCreatorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(filter: #Predicate<Event> { $0.statusRaw == "scheduled" })
    private var scheduledEvents: [Event]

    var onSaved: (() -> Void)?

    private let mode: EventCreatorMode
    private let editingEvent: Event?
    private let reminderEvent: Event?

    @State private var name = ""
    @State private var selectedCategory: Category?
    @State private var ruleStates: [NotificationTiming: RuleState]
    @State private var scheduledDate: Date
    @State private var memo = ""
    @State private var urlString = ""
    @State private var amountText = ""
    @State private var notifyTime: Date
    @State private var showCategoryManager = false
    @State private var showValidationAlert = false
    @State private var validationMessage = ""
    @State private var showPremiumView = false
    @State private var showLimitAlert = false

    private static let freeEventLimit = 5

    private enum CharacterLimit {
        static let name = 40
        static let memo = 500
        static let url = 2_048
        static let notificationMessage = 50
    }

    // MARK: - New

    init(onSaved: (() -> Void)? = nil) {
        self.mode = .new
        self.editingEvent = nil
        self.reminderEvent = nil
        self.onSaved = onSaved
        _ruleStates = State(initialValue: defaultRuleStates())
        _scheduledDate = State(initialValue: .now)
        _notifyTime = State(initialValue: Calendar.current.date(from: DateComponents(hour: 9, minute: 0)) ?? Date())
    }

    // MARK: - Edit existing

    init(event: Event, onSaved: (() -> Void)? = nil) {
        self.mode = .edit(event)
        self.editingEvent = event
        self.reminderEvent = nil
        self.onSaved = onSaved
        _name = State(initialValue: event.name)
        _selectedCategory = State(initialValue: event.category)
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
        _notifyTime = State(initialValue: Calendar.current.date(from: DateComponents(hour: event.notifyHour, minute: event.notifyMinute)) ?? Date())

        _ruleStates = State(initialValue: Self.buildRuleStates(from: event.notificationRules, name: event.name))
    }

    // MARK: - Copy from completed event (next event creation)

    init(copyingFrom source: Event, suggestedDate: Date? = nil, onSaved: (() -> Void)? = nil) {
        self.mode = .copyFrom(source)
        self.editingEvent = nil
        self.reminderEvent = nil
        self.onSaved = onSaved
        _name = State(initialValue: source.name)
        _selectedCategory = State(initialValue: source.category)
        _scheduledDate = State(initialValue: suggestedDate ?? .now)
        _memo = State(initialValue: "")
        _urlString = State(initialValue: "")
        _amountText = State(initialValue: "")
        _notifyTime = State(initialValue: Calendar.current.date(from: DateComponents(hour: source.notifyHour, minute: source.notifyMinute)) ?? Date())

        _ruleStates = State(initialValue: Self.buildRuleStates(from: source.notificationRules, name: source.name))
    }

    // MARK: - From reminder (schedule a reminder event)

    init(reminder: Event, onSaved: (() -> Void)? = nil) {
        self.mode = .fromReminder(reminder)
        self.editingEvent = nil
        self.reminderEvent = reminder
        self.onSaved = onSaved
        _name = State(initialValue: reminder.name)
        _selectedCategory = State(initialValue: reminder.category)
        _scheduledDate = State(initialValue: .now)
        _memo = State(initialValue: reminder.memo)
        _urlString = State(initialValue: reminder.urlString)
        _amountText = State(initialValue: "")
        _notifyTime = State(initialValue: Calendar.current.date(from: DateComponents(hour: reminder.notifyHour, minute: reminder.notifyMinute)) ?? Date())

        _ruleStates = State(initialValue: Self.buildRuleStates(from: reminder.notificationRules, name: reminder.name))
    }

    private static func buildRuleStates(from rules: [NotificationRule]?, name: String) -> [NotificationTiming: RuleState] {
        var states: [NotificationTiming: RuleState] = [:]
        for timing in NotificationTiming.allCases {
            if let rule = rules?.first(where: { $0.timing == timing }) {
                let msg = isDefaultMessage(rule.message, for: timing)
                    ? defaultNotificationMessage(for: timing, name: name)
                    : rule.message
                let totalDays = rule.customDaysBefore ?? 3
                let months = totalDays / 30
                let days = totalDays % 30
                states[timing] = RuleState(isOn: true, message: msg, customDays: days, customMonths: months)
            } else {
                states[timing] = RuleState(isOn: false, message: defaultNotificationMessage(for: timing, name: name), customDays: 3, customMonths: 0)
            }
        }
        return states
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var isFromReminder: Bool {
        if case .fromReminder = mode { return true }
        return false
    }

    private var hasEnabledRule: Bool {
        ruleStates.values.contains { $0.isOn }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
        && selectedCategory != nil
        && hasEnabledRule
    }

    private var navigationTitle: String {
        switch mode {
        case .new: "予定を作成"
        case .edit: "予定の編集"
        case .copyFrom: "次回の予定を作成"
        case .fromReminder: "予定日を設定"
        }
    }

    var body: some View {
        Form {
            Section {
                Text(navigationTitle)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
            }
            .listSectionSpacing(.compact)

            Section("予定名") {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("例: 免許更新", text: $name)
                    characterCounter(for: name, limit: CharacterLimit.name)
                }
            }

            Section("カテゴリ") {
                categoryChips
            }

            Section("予定日") {
                DatePicker("予定日", selection: $scheduledDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "ja_JP"))
            }

            Section {
                ForEach(NotificationTiming.allCases, id: \.self) { timing in
                    timingRow(timing)
                }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("通知タイミング")
                    Text("通知内容もカスタマイズできます。")
                        .font(.caption)
                        .foregroundStyle(Palette.inkFaint)
                        .textCase(nil)
                }
            }

            Section("通知時刻") {
                DatePicker(
                    "通知を届ける時刻",
                    selection: $notifyTime,
                    displayedComponents: .hourAndMinute
                )
                .datePickerStyle(.compact)
            }

            Section("メモ") {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("メモを入力", text: $memo, axis: .vertical)
                        .lineLimit(3...6)
                    characterCounter(for: memo, limit: CharacterLimit.memo)
                }
            }

            Section("URL") {
                VStack(alignment: .leading, spacing: 6) {
                    TextField(
                        "",
                        text: $urlString,
                        prompt: Text("URLを入力")
                            .foregroundStyle(Palette.inkFaint)
                    )
                        .foregroundStyle(Palette.inkSoft)
                        .foregroundColor(Palette.inkSoft)
                        .tint(Palette.inkSoft)
                        .accentColor(Palette.inkSoft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }

            Section("金額") {
                HStack {
                    Text("¥")
                        .foregroundStyle(Palette.inkSoft)
                    TextField("0", text: $amountText)
                        .keyboardType(.numberPad)
                }
            }

            Section {
                Button { Task { await save() } } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(canSave ? Palette.ink : Palette.line)
                        .clipShape(Circle())
                }
                .disabled(!canSave)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }

            Section {
                Spacer().frame(height: 60)
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .alert("入力内容を確認してください", isPresented: $showValidationAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(validationMessage)
        }
        .alert("予定の上限に達しました", isPresented: $showLimitAlert) {
            Button("プレミアムを見る") { showPremiumView = true }
            Button("閉じる", role: .cancel) {}
        } message: {
            Text("無料プランでは予定は\(Self.freeEventLimit)件までです。プレミアムにアップグレードすると無制限に登録できます。")
        }
        .sheet(isPresented: $showPremiumView) {
            NavigationStack {
                PremiumView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { showPremiumView = false } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.inkSoft)
                            }
                        }
                    }
            }
        }
        .sheet(isPresented: $showCategoryManager) {
            CategoryManagerView()
        }
        .task(id: name) {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let currentName = name
            for timing in NotificationTiming.allCases {
                guard var state = ruleStates[timing] else { continue }
                if timing == .custom { continue }
                let isDefault = Self.isDefaultMessage(state.message, for: timing)
                if isDefault {
                    state.message = defaultNotificationMessage(for: timing, name: currentName)
                    ruleStates[timing] = state
                }
            }
        }
        .onChange(of: scheduledDate) { _, newDate in
            for timing in NotificationTiming.allCases {
                guard var state = ruleStates[timing] else { continue }
                let daysBefore = timing == .custom ? state.totalDaysBefore : timing.daysBefore(custom: nil)
                guard let fireDate = Calendar.current.date(byAdding: .day, value: -daysBefore, to: newDate) else { continue }
                let isPast = fireDate < Calendar.current.startOfDay(for: .now)

                if isPast && state.isOn {
                    state.isOn = false
                    state.autoDisabled = true
                    ruleStates[timing] = state
                } else if !isPast && state.autoDisabled {
                    state.isOn = true
                    state.autoDisabled = false
                    ruleStates[timing] = state
                }
            }
        }
        .onChange(of: ruleStates[.custom]?.customMonths) { _, _ in
            updateCustomTimingState()
        }
        .onChange(of: ruleStates[.custom]?.customDays) { _, _ in
            updateCustomTimingState()
        }
        .onChange(of: ruleStates[.custom]?.isOn) { oldVal, newVal in
            guard let newVal, let oldVal else { return }
            guard var state = ruleStates[.custom] else { return }
            if newVal && !oldVal {
                // ユーザーが手動でONにした
                let past = isPastTiming(.custom, state: state)
                if past {
                    state.isOn = false
                    state.autoDisabled = true
                    ruleStates[.custom] = state
                }
            } else if !newVal && oldVal && !state.autoDisabled {
                // ユーザーが手動でOFFにした（autoDisabledでない場合のみ）
                state.autoDisabled = false
                ruleStates[.custom] = state
            }
        }
    }

    private func updateCustomTimingState() {
        guard var state = ruleStates[.custom] else { return }
        let daysBefore = state.totalDaysBefore
        guard let fireDate = Calendar.current.date(byAdding: .day, value: -daysBefore, to: scheduledDate) else { return }
        let past = fireDate < Calendar.current.startOfDay(for: .now)

        if !past && state.autoDisabled {
            state.isOn = true
            state.autoDisabled = false
            ruleStates[.custom] = state
        } else if past && state.isOn {
            state.isOn = false
            state.autoDisabled = true
            ruleStates[.custom] = state
        }
    }

    private static func isDefaultMessage(_ message: String, for timing: NotificationTiming) -> Bool {
        if timing == .custom { return message.isEmpty }
        let pattern: String
        switch timing {
        case .sameDay:     pattern = "今日は.*の予定があります"
        case .dayBefore:   pattern = "明日は.*の予定があります"
        case .weekBefore:  pattern = "1週間後に.*の予定があります"
        case .monthBefore: pattern = "1ヶ月後に.*の予定があります"
        case .custom:      return false
        }
        return message.range(of: pattern, options: .regularExpression) != nil
            || message == defaultNotificationMessage(for: timing, name: "")
            || message == "今日が予定日です"
            || message == "明日が予定日です"
            || message == "1週間後に予定があります"
            || message == "1ヶ月後に予定があります"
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

    private func isPastTiming(_ timing: NotificationTiming, state: RuleState) -> Bool {
        let daysBefore = timing == .custom ? state.totalDaysBefore : timing.daysBefore(custom: nil)
        guard let fireDate = Calendar.current.date(byAdding: .day, value: -daysBefore, to: scheduledDate) else { return false }
        return fireDate < Calendar.current.startOfDay(for: .now)
    }

    private func timingRow(_ timing: NotificationTiming) -> some View {
        let binding = Binding(
            get: { ruleStates[timing] ?? RuleState(isOn: false, message: "", customDays: 3) },
            set: { ruleStates[timing] = $0 }
        )
        let past = isPastTiming(timing, state: binding.wrappedValue)

        let isCustom = timing == .custom
        let showCustomEditor = isCustom && (binding.wrappedValue.isOn || binding.wrappedValue.autoDisabled)

        return VStack(alignment: .leading, spacing: 8) {
            Toggle(timing.label, isOn: binding.isOn)
                .disabled(isCustom ? false : past)

            if showCustomEditor {
                HStack(spacing: 8) {
                    Stepper(
                        "\(binding.wrappedValue.customMonths)ヶ月",
                        value: binding.customMonths,
                        in: 0...24
                    )
                    .font(.subheadline)

                    Stepper(
                        "\(binding.wrappedValue.customDays)日前",
                        value: binding.customDays,
                        in: 0...29
                    )
                    .font(.subheadline)
                }
            }

            if past && (binding.wrappedValue.isOn || binding.wrappedValue.autoDisabled || !isCustom) {
                Text("予定日に対して過去のため設定できません")
                    .font(.caption)
                    .foregroundStyle(Palette.inkFaint)
            }

            if binding.wrappedValue.isOn && !past {
                TextField("通知メッセージ", text: binding.message, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)

                characterCounter(for: binding.wrappedValue.message, limit: CharacterLimit.notificationMessage)
            }
        }
    }

    private func characterCounter(for text: String, limit: Int) -> some View {
        let remaining = limit - text.count
        return Text(remaining >= 0 ? "残り\(remaining)文字" : "\(-remaining)文字超過")
            .font(.caption2)
            .foregroundStyle(remaining >= 0 ? Palette.inkFaint : .red)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var characterLimitErrorMessage: String? {
        var errors: [String] = []

        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        if trimmedName.count > CharacterLimit.name {
            errors.append("予定名は\(CharacterLimit.name)文字以内にしてください。")
        }

        if memo.count > CharacterLimit.memo {
            errors.append("メモは\(CharacterLimit.memo)文字以内にしてください。")
        }

        if urlString.count > CharacterLimit.url {
            errors.append("URLは\(CharacterLimit.url)文字以内にしてください。")
        }

        let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedURL.isEmpty, !isValidHTTPURL(trimmedURL) {
            errors.append("URLは http:// または https:// で始まる正しいURLを入力してください。")
        }

        if ruleStates.values.contains(where: { $0.isOn && $0.message.count > CharacterLimit.notificationMessage }) {
            errors.append("通知メッセージは\(CharacterLimit.notificationMessage)文字以内にしてください。")
        }

        return errors.isEmpty ? nil : errors.joined(separator: "\n")
    }

    private func isValidHTTPURL(_ value: String) -> Bool {
        guard let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = components.host,
              !host.isEmpty
        else {
            return false
        }

        return URL(string: value) != nil
    }

    // MARK: - Save

    private func save() async {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let category = selectedCategory else { return }

        if let message = characterLimitErrorMessage {
            validationMessage = message
            showValidationAlert = true
            return
        }

        let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)

        let comps = Calendar.current.dateComponents([.hour, .minute], from: notifyTime)
        let h = comps.hour ?? 9
        let m = comps.minute ?? 0

        let amount: Decimal? = if let value = Int(amountText), value > 0 {
            Decimal(value)
        } else {
            nil
        }

        switch mode {
        case .edit(let event):
            event.name = trimmed
            event.category = category
            event.scheduledDate = scheduledDate
            event.memo = memo
            event.urlString = trimmedURL
            event.amount = amount
            event.notifyHour = h
            event.notifyMinute = m

            if let existing = event.notificationRules {
                for rule in existing { modelContext.delete(rule) }
            }
            insertRules(for: event)
            try? modelContext.save()
            await NotificationScheduler.shared.scheduleNotifications(for: event, context: modelContext)

        case .fromReminder(let reminder):
            NotificationScheduler.shared.cancelNotifications(for: reminder)
            reminder.name = trimmed
            reminder.category = category
            reminder.scheduledDate = scheduledDate
            reminder.memo = memo
            reminder.urlString = trimmedURL
            reminder.amount = amount
            reminder.notifyHour = h
            reminder.notifyMinute = m
            reminder.status = .scheduled
            reminder.reminderIntervalMonths = nil

            if let existing = reminder.notificationRules {
                for rule in existing { modelContext.delete(rule) }
            }
            insertRules(for: reminder)
            try? modelContext.save()
            await NotificationScheduler.shared.scheduleNotifications(for: reminder, context: modelContext)

        case .new, .copyFrom:
            if !PremiumStore.shared.isUnlocked && scheduledEvents.count >= Self.freeEventLimit {
                showLimitAlert = true
                return
            }
            let event = Event(name: trimmed, category: category, scheduledDate: scheduledDate)
            event.memo = memo
            event.urlString = trimmedURL
            event.amount = amount
            event.notifyHour = h
            event.notifyMinute = m
            modelContext.insert(event)
            insertRules(for: event)
            try? modelContext.save()
            await NotificationScheduler.shared.scheduleNotifications(for: event, context: modelContext)
        }

        onSaved?()
        dismiss()
    }

    private func insertRules(for event: Event) {
        for timing in NotificationTiming.allCases {
            guard let state = ruleStates[timing], state.isOn else { continue }
            // 予定日に対して過去の通知タイミングは保存しない
            if isPastTiming(timing, state: state) { continue }
            let rule = NotificationRule(
                timing: timing,
                message: state.message,
                customDaysBefore: timing == .custom ? state.totalDaysBefore : nil
            )
            rule.event = event
            modelContext.insert(rule)
        }
    }
}

// MARK: - RuleState

struct RuleState {
    var isOn: Bool
    var message: String
    var customDays: Int
    var customMonths: Int = 0
    var autoDisabled: Bool = false

    var totalDaysBefore: Int {
        customMonths * 30 + customDays
    }
}

func defaultRuleStates(name: String = "") -> [NotificationTiming: RuleState] {
    var states: [NotificationTiming: RuleState] = [:]
    for timing in NotificationTiming.allCases {
        let isOn = timing == .dayBefore || timing == .weekBefore
        states[timing] = RuleState(isOn: isOn, message: defaultNotificationMessage(for: timing, name: name), customDays: 3)
    }
    return states
}

func defaultNotificationMessage(for timing: NotificationTiming, name: String = "") -> String {
    let label = name.isEmpty ? "予定" : name
    switch timing {
    case .sameDay:     return "今日は\(label)の予定があります"
    case .dayBefore:   return "明日は\(label)の予定があります"
    case .weekBefore:  return "1週間後に\(label)の予定があります"
    case .monthBefore: return "1ヶ月後に\(label)の予定があります"
    case .custom:      return ""
    }
}
