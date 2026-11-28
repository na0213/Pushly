import SwiftUI
import SwiftData
import PhotosUI

enum EventCreatorMode {
    case new
    case edit(Event)
    case copyFrom(Event)
    case recurringEdit(Event)  // v0.6: 定期予定 (.recurring) の編集
    case makeRecurring(Event)  // v0.7: 既存の scheduled 予定を定期化する
    // .fromReminder は v0.6 で削除（ストック廃止に伴う）
}

struct EventCreatorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(filter: #Predicate<Event> { $0.statusRaw == "scheduled" })
    private var scheduledEvents: [Event]
    /// 無料枠は scheduled + recurring の合算で判定する（HomeView の「+」ボタンと同基準）
    @Query(filter: #Predicate<Event> { $0.statusRaw == "recurring" })
    private var recurringEvents: [Event]
    /// 同名チェック用：全予定（履歴・定期含む）
    @Query private var allEvents: [Event]

    var onSaved: (() -> Void)?

    private let mode: EventCreatorMode
    private let editingEvent: Event?

    @State private var name = ""
    @State private var selectedCategory: Category?
    @State private var ruleStates: [NotificationTiming: RuleState]
    @State private var scheduledDate: Date
    @State private var memo = ""
    @State private var urlString = ""
    @State private var amountText = ""
    @State private var notifyTime: Date

    // v0.6 定期予定編集用
    @State private var cycleIntervalValue: Int = 1
    @State private var cycleUnit: CycleUnit = .month
    @State private var cycleAnchorDay: Int = 1
    @State private var initialIntervalMonths: Int = 1
    @State private var initialAnchorDay: Int = 1
    /// 間隔の単位に「週」を選んでいるか（毎週・曜日固定）
    @State private var isWeeklyCycle = false
    @State private var cycleWeekdays: WeekdaySet = []
    @State private var weeklyKeepsHistory = false
    @State private var showUnsetConfirmation = false
    /// 新規作成（.new）で「定期予定にする」トグルが ON かどうか
    @State private var createAsRecurring = false
    @State private var premiumStore = PremiumStore.shared
    @State private var showCategoryManager = false
    @State private var showValidationAlert = false
    @State private var validationMessage = ""
    @State private var showPremiumView = false
    @State private var showLimitAlert = false
    @State private var showNotifyTimePicker = false
    @FocusState private var isNameFocused: Bool
    @State private var imageDatas: [Data] = []
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var showImageFullScreen = false
    @State private var fullScreenIndex: Int = 0

    private static let maxImages = Event.maxImageSlots

    @ViewBuilder
    private func requiredHeader(_ title: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Text("*")
                .foregroundStyle(.red)
        }
    }

    private static let freeEventLimit = 5

    private enum CharacterLimit {
        static let name = 40
        static let memo = 500
        static let url = 2_048
        // 既定文（例:「1週間後に{予定名}の予定があります」）は予定名が最大40文字のとき
        // 53文字に達するため、既定文がそのまま収まり多少の編集も効く余裕を持たせる
        static let notificationMessage = 60
    }

    // MARK: - New

    init(onSaved: (() -> Void)? = nil) {
        self.mode = .new
        self.editingEvent = nil
        self.onSaved = onSaved
        _ruleStates = State(initialValue: defaultRuleStates())
        _scheduledDate = State(initialValue: .now)
        _notifyTime = State(initialValue: Calendar.current.date(from: DateComponents(hour: 9, minute: 0)) ?? Date())
    }

    // MARK: - Edit existing

    init(event: Event, onSaved: (() -> Void)? = nil) {
        self.mode = .edit(event)
        self.editingEvent = event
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
        _imageDatas = State(initialValue: event.allImages)

        _ruleStates = State(initialValue: Self.buildRuleStates(from: event.notificationRules, name: event.name))
    }

    // MARK: - Copy from completed event (next event creation)

    init(copyingFrom source: Event, suggestedDate: Date? = nil, onSaved: (() -> Void)? = nil) {
        self.mode = .copyFrom(source)
        self.editingEvent = nil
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

    // MARK: - Recurring edit (v0.6)

    init(editingRecurring event: Event, onSaved: (() -> Void)? = nil) {
        self.mode = .recurringEdit(event)
        self.editingEvent = event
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
        _imageDatas = State(initialValue: event.allImages)
        _ruleStates = State(initialValue: Self.buildRuleStates(from: event.notificationRules, name: event.name))

        let interval = event.recurringIntervalMonths ?? 1
        let anchor = event.recurringAnchorDay ?? Calendar.current.component(.day, from: event.scheduledDate)
        let decomposed = CycleUnit.decompose(months: interval)
        _cycleIntervalValue = State(initialValue: decomposed.value)
        _cycleUnit = State(initialValue: decomposed.unit)
        _cycleAnchorDay = State(initialValue: anchor)
        _initialIntervalMonths = State(initialValue: interval)
        _initialAnchorDay = State(initialValue: anchor)

        if let weekdays = event.recurringWeekdays {
            _isWeeklyCycle = State(initialValue: true)
            _cycleWeekdays = State(initialValue: weekdays)
            _weeklyKeepsHistory = State(initialValue: event.weeklyKeepsHistory)
        }
    }

    // MARK: - Make recurring (v0.7): 既存 scheduled 予定を定期化

    init(makeRecurring event: Event, onSaved: (() -> Void)? = nil) {
        self.mode = .makeRecurring(event)
        self.editingEvent = event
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
        _imageDatas = State(initialValue: event.allImages)
        _ruleStates = State(initialValue: Self.buildRuleStates(from: event.notificationRules, name: event.name))

        // 定期化の周期は既定 1ヶ月。発生日（anchorDay）は既存の予定日の「日」から導出する。
        let anchor = Calendar.current.component(.day, from: event.scheduledDate)
        _cycleIntervalValue = State(initialValue: 1)
        _cycleUnit = State(initialValue: .month)
        _cycleAnchorDay = State(initialValue: anchor)
        _initialIntervalMonths = State(initialValue: 1)
        _initialAnchorDay = State(initialValue: anchor)
    }

    private var isRecurringEdit: Bool {
        if case .recurringEdit = mode { return true }
        return false
    }

    private var isMakeRecurring: Bool {
        if case .makeRecurring = mode { return true }
        return false
    }

    /// 新規作成で定期予定として保存するか
    private var isNewRecurring: Bool {
        if case .new = mode { return createAsRecurring }
        return false
    }

    /// 周期入力の「表示値 + 単位」を実際の月数に換算した値。
    private var effectiveIntervalMonths: Int {
        cycleUnit.months(for: cycleIntervalValue)
    }

    /// 毎週の定期予定として入力中か。
    /// 「週」を選んだ後に「定期予定にする」を OFF に戻した場合は、単発予定として扱う。
    private var isWeekly: Bool {
        isWeeklyCycle && (isRecurringEdit || isNewRecurring || isMakeRecurring)
    }

    /// 選べる通知タイミング。
    /// 毎週の予定は次の回がすぐ来るため、1週間以上前の通知は意味を持たない。
    private var availableTimings: [NotificationTiming] {
        isWeekly ? [.sameDay, .dayBefore] : NotificationTiming.allCases
    }

    /// 通知タイミングの過去判定に使う予定日。
    /// 毎週の予定はくり返し鳴り、どのタイミングも過去にならないので十分先の日付にする。
    private var timingBaseDate: Date {
        guard isWeekly else { return scheduledDate }
        return Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? scheduledDate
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
                states[timing] = RuleState(isOn: false, message: defaultNotificationMessage(for: timing, name: name), customDays: 2, customMonths: 0)
            }
        }
        return states
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    /// 「次回の予定を作成」モードか（予定名は編集不可・同名で次を作る）
    private var isCopyFrom: Bool {
        if case .copyFrom = mode { return true }
        return false
    }

    private var hasEnabledRule: Bool {
        ruleStates.contains { timing, state in
            availableTimings.contains(timing) && state.isOn && !isPastTiming(timing, state: state)
        }
    }

    /// すべての通知タイミングが過去（= 通知を1つも設定不可能）。
    /// 過去日の予定を遡入力するときに発生する状態。
    private var noNotificationCanFire: Bool {
        availableTimings.allSatisfy { timing in
            let state = ruleStates[timing] ?? RuleState(isOn: false, message: "", customDays: 2)
            return isPastTiming(timing, state: state)
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
        && selectedCategory != nil
        && (hasEnabledRule || noNotificationCanFire)
        && !activeNameDuplicateExists
        && (!isWeekly || !cycleWeekdays.isEmpty)
    }

    /// 同名（予定名＋カテゴリ）のアクティブ予定がすでに他にあるか。
    /// アクティブ = scheduled / recurring。履歴(completed)は対象外。自分自身は除外。
    /// 「次回の予定を作成」(copyFrom) は元予定を完了させ同名で次を作る正規動作なので常に false。
    private var activeNameDuplicateExists: Bool {
        if isCopyFrom { return false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let categoryID = selectedCategory?.id else { return false }
        let editingID = editingEvent?.id
        return allEvents.contains { e in
            e.id != editingID
                && (e.status == .scheduled || e.status == .recurring)
                && e.name == trimmed
                && e.category?.id == categoryID
        }
    }

    private var navigationTitle: String {
        switch mode {
        case .new: createAsRecurring ? "定期予定を作成" : "予定を作成"
        case .edit: "予定の編集"
        case .copyFrom: "次回の予定を作成"
        case .recurringEdit: "定期予定の編集"
        case .makeRecurring: "定期予定にする"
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

            if isCopyFrom {
                // 「次回の予定を作成」は同じ予定名で次を作る機能に絞り、予定名は編集不可。
                // 入力欄と誤認しないよう、グレー表示＋ロックアイコンで「変更不可」を明示する。
                Section {
                    HStack(spacing: 8) {
                        Text(name)
                            .foregroundStyle(Palette.inkSoft)
                        Spacer()
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.inkFaint)
                    }
                    .listRowBackground(Palette.ink.opacity(0.04))
                } header: {
                    Text("予定名")
                } footer: {
                    Text("別の予定名にしたい場合は新規作成してください。")
                        .font(.caption)
                        .foregroundStyle(Palette.inkFaint)
                }
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("例: 歯医者の予約", text: $name)
                            .focused($isNameFocused)
                        characterCounter(for: name, limit: CharacterLimit.name)

                        if activeNameDuplicateExists {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "exclamationmark.circle")
                                    .font(.system(size: 11))
                                Text("同じカテゴリに同じ名前の予定があります。別の名前にしてください。")
                                    .font(.caption)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundStyle(.red.opacity(0.85))
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isNameFocused = true
                    }
                } header: {
                    requiredHeader("予定名")
                }
            }

            Section {
                categoryChips
            } header: {
                requiredHeader("カテゴリ")
            }

            if case .new = mode {
                Section {
                    Toggle("定期予定にする", isOn: $createAsRecurring.animation(.easeInOut(duration: 0.2)))
                        .tint(Palette.ink)
                } footer: {
                    Text("ON にすると、設定した周期で次回予定が自動で作成され続けます。サブスクや健診など、繰り返す予定に。")
                        .font(.caption)
                        .foregroundStyle(Palette.inkFaint)
                }
            }

            if isRecurringEdit {
                cycleSection
            } else if isNewRecurring || isMakeRecurring {
                recurringDateAndCycleSection
            } else {
                Section("予定日") {
                    DatePicker("予定日", selection: $scheduledDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .environment(\.locale, Locale(identifier: "ja_JP"))
                }
            }

            Section {
                ForEach(availableTimings, id: \.self) { timing in
                    timingRow(timing)
                }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    if noNotificationCanFire {
                        // 過去日選択時は「通知タイミング」を必須扱いしない
                        Text("通知タイミング")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.inkSoft)
                            .textCase(nil)
                        Text("予定日が過去のため、通知は設定されません。そのまま保存できます。")
                            .font(.caption)
                            .foregroundStyle(Palette.inkFaint)
                            .textCase(nil)
                    } else {
                        requiredHeader("通知タイミング")
                        Text("通知内容もカスタマイズできます。1つ以上の通知を設定してください。")
                            .font(.caption)
                            .foregroundStyle(Palette.inkFaint)
                            .textCase(nil)
                    }
                }
            }

            Section("通知時刻") {
                Button {
                    isNameFocused = false
                    showNotifyTimePicker = true
                } label: {
                    HStack {
                        Text("通知を届ける時刻")
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Text(notifyTime.formatted(date: .omitted, time: .shortened))
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                .buttonStyle(.plain)
            }

            Section("メモ") {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("メモを入力", text: $memo, axis: .vertical)
                        .lineLimit(3...6)
                    characterCounter(for: memo, limit: CharacterLimit.memo)
                }
            }

            imageSection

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

            if isRecurringEdit {
                Section {
                    Button(role: .destructive) {
                        showUnsetConfirmation = true
                    } label: {
                        Text("定期を解除")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                } footer: {
                    Text("次回予定 (\(unsetRemainingDate.formattedYMD())) は通常の予定として残ります。それ以降の自動作成は停止します。")
                        .font(.caption)
                        .foregroundStyle(Palette.inkFaint)
                }
            }

            Section {
                Spacer().frame(height: 60)
            }
            .listRowBackground(Color.clear)
        }
        // タイトルはフォーム内の大見出しで表示するため、ナビバー側は空にして重複を避ける。
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .alert("入力内容を確認してください", isPresented: $showValidationAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(validationMessage)
        }
        .alert("定期予定を解除しますか？", isPresented: $showUnsetConfirmation) {
            Button("解除する", role: .destructive) {
                Task { await unsetRecurring() }
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("次回予定 (\(unsetRemainingDate.formattedYMD())) は通常の予定として残ります。それ以降の自動作成は停止します。")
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
        .sheet(isPresented: $showNotifyTimePicker) {
            NavigationStack {
                DatePicker(
                    "通知を届ける時刻",
                    selection: $notifyTime,
                    displayedComponents: .hourAndMinute
                )
                .datePickerStyle(.wheel)
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .navigationTitle("通知時刻")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("完了") {
                            showNotifyTimePicker = false
                        }
                    }
                }
            }
            .presentationDetents([.height(300)])
            .presentationDragIndicator(.visible)
        }
        .task {
            await premiumStore.checkEntitlement()
        }
        .onChange(of: selectedPhotos) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task {
                var newImages: [Data] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data),
                       let compressed = ImageCompressor.compress(uiImage) {
                        newImages.append(compressed)
                    }
                }
                await MainActor.run {
                    let space = Self.maxImages - imageDatas.count
                    imageDatas.append(contentsOf: newImages.prefix(space))
                    selectedPhotos = []
                }
            }
        }
        .onChange(of: name) { _, newName in
            syncDefaultNotificationMessages(to: newName)
        }
        .onChange(of: scheduledDate) { _, _ in
            reconcilePastTimings(for: timingBaseDate)
        }
        .onChange(of: isWeekly) { _, _ in
            reconcilePastTimings(for: timingBaseDate)
        }
        .onAppear {
            // 初期表示時にも実行。既定 ON の「1日前/1週間前」が予定日（新規作成の初期値=今日）
            // に対して過去になる場合、うっすら緑のまま残らないよう即座に OFF へ揃える。
            reconcilePastTimings(for: timingBaseDate)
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

    private func syncDefaultNotificationMessages(to currentName: String) {
        for timing in NotificationTiming.allCases where timing != .custom {
            guard var state = ruleStates[timing],
                  Self.isDefaultMessage(state.message, for: timing)
            else {
                continue
            }
            state.message = defaultNotificationMessage(for: timing, name: currentName)
            ruleStates[timing] = state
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

    // MARK: - Image Section

    @ViewBuilder
    private var imageSection: some View {
        Section {
            if premiumStore.isUnlocked {
                premiumImageContent
            } else {
                freeImageContent
            }
        } header: {
            HStack(spacing: 6) {
                Text("画像")
                if !premiumStore.isUnlocked {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.premium)
                }
            }
        }
    }

    @ViewBuilder
    private var premiumImageContent: some View {
        VStack(spacing: 12) {
            if !imageDatas.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(imageDatas.enumerated()), id: \.offset) { index, data in
                            if let uiImage = UIImage(data: data) {
                                ZStack(alignment: .topTrailing) {
                                    Button {
                                        fullScreenIndex = index
                                        showImageFullScreen = true
                                    } label: {
                                        Image(uiImage: uiImage)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 120, height: 120)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        imageDatas.remove(at: index)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 22))
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(4)
                                }
                            }
                        }
                    }
                }
                .fullScreenCover(isPresented: $showImageFullScreen) {
                    ImageGalleryFullScreenView(
                        images: imageDatas.compactMap { UIImage(data: $0) },
                        startIndex: fullScreenIndex
                    ) {
                        showImageFullScreen = false
                    }
                }
            }

            if imageDatas.count < Self.maxImages {
                PhotosPicker(
                    selection: $selectedPhotos,
                    maxSelectionCount: Self.maxImages - imageDatas.count,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    HStack {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 18))
                            .foregroundStyle(Palette.inkSoft)
                        Text(imageDatas.isEmpty ? "画像を追加（最大\(Self.maxImages)枚）" : "画像を追加（\(imageDatas.count)/\(Self.maxImages)）")
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                    }
                }
            } else {
                Text("画像は最大\(Self.maxImages)枚まで追加できます")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkFaint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var freeImageContent: some View {
        Button {
            showPremiumView = true
        } label: {
            HStack {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 18))
                    .foregroundStyle(Palette.inkFaint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("画像を追加")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.inkFaint)
                    Text("プレミアム機能")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.premium)
                }
                Spacer()
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkFaint)
            }
        }
        .buttonStyle(.plain)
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

    /// 指定日を予定日として、過去になる通知タイミングを自動 OFF にする。
    /// あとから未来日に戻った場合は autoDisabled だったものを ON へ復元する。
    /// 日付変更時(.onChange)と初期表示時(.onAppear)の両方から呼ぶ。
    private func reconcilePastTimings(for date: Date) {
        let cal = Calendar.current
        let daysUntilEvent = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: date)).day ?? 0
        for timing in NotificationTiming.allCases {
            guard var state = ruleStates[timing] else { continue }
            // 予定日が今日・明日の場合、カスタムは当日・1日前と重複するので強制 OFF
            if timing == .custom && daysUntilEvent < 2 {
                if state.isOn {
                    state.isOn = false
                    state.autoDisabled = false
                    ruleStates[timing] = state
                }
                continue
            }
            let daysBefore = timing == .custom ? state.totalDaysBefore : timing.daysBefore(custom: nil)
            guard let fireDate = cal.date(byAdding: .day, value: -daysBefore, to: date) else { continue }
            let isPast = fireDate < cal.startOfDay(for: .now)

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

        // 当日予定（予定日=今日）は「当日」以外の標準タイミングがすべて過去になり、
        // 唯一有効なのが「当日」通知。通知は必須項目なので、当日のときは「当日」を自動 ON にする。
        // 未来日へ戻したら、自動 ON だった分だけ元（OFF）へ復元する。
        if var sameDay = ruleStates[.sameDay] {
            if daysUntilEvent == 0 {
                if !sameDay.isOn {
                    sameDay.isOn = true
                    sameDay.autoEnabled = true
                    ruleStates[.sameDay] = sameDay
                }
            } else if sameDay.autoEnabled {
                sameDay.isOn = false
                sameDay.autoEnabled = false
                ruleStates[.sameDay] = sameDay
            }
        }
    }

    private func isPastTiming(_ timing: NotificationTiming, state: RuleState) -> Bool {
        let daysBefore = timing == .custom ? state.totalDaysBefore : timing.daysBefore(custom: nil)
        guard let fireDate = Calendar.current.date(byAdding: .day, value: -daysBefore, to: timingBaseDate) else { return false }
        return fireDate < Calendar.current.startOfDay(for: .now)
    }

    private func timingRow(_ timing: NotificationTiming) -> some View {
        let binding = Binding(
            get: { ruleStates[timing] ?? RuleState(isOn: false, message: "", customDays: 2) },
            set: { ruleStates[timing] = $0 }
        )
        let past = isPastTiming(timing, state: binding.wrappedValue)

        let isCustom = timing == .custom
        let cal = Calendar.current
        let daysUntilEvent = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: scheduledDate)).day ?? 0
        let customRedundant = isCustom && daysUntilEvent < 2
        let showCustomEditor = isCustom && !customRedundant && (binding.wrappedValue.isOn || binding.wrappedValue.autoDisabled)

        return VStack(alignment: .leading, spacing: 8) {
            Toggle(timing.label, isOn: binding.isOn)
                .disabled(isCustom ? customRedundant : past)

            if showCustomEditor {
                customDatePicker(binding: binding)
            }

            if customRedundant {
                Text("予定日が近いため、当日や1日前の通知をご利用ください")
                    .font(.caption)
                    .foregroundStyle(Palette.inkFaint)
            } else if past && (binding.wrappedValue.isOn || binding.wrappedValue.autoDisabled || !isCustom) {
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

    @ViewBuilder
    private func customDatePicker(binding: Binding<RuleState>) -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let scheduledDay = cal.startOfDay(for: scheduledDate)
        // 当日（0日前）は「当日」トグルが担当するため、カスタムは予定日の前日までに制限する
        let dayBeforeScheduled = cal.date(byAdding: .day, value: -1, to: scheduledDay) ?? scheduledDay
        let lowerBound = min(today, dayBeforeScheduled)
        let upperBound = max(today, dayBeforeScheduled)

        let notificationDateBinding = Binding<Date>(
            get: {
                Calendar.current.date(
                    byAdding: .day,
                    value: -binding.wrappedValue.totalDaysBefore,
                    to: scheduledDate
                ) ?? scheduledDate
            },
            set: { newDate in
                let cal = Calendar.current
                let days = cal.dateComponents(
                    [.day],
                    from: cal.startOfDay(for: newDate),
                    to: cal.startOfDay(for: scheduledDate)
                ).day ?? 0
                var state = binding.wrappedValue
                let safeDays = max(0, days)
                state.customMonths = safeDays / 30
                state.customDays = safeDays % 30
                binding.wrappedValue = state
            }
        )

        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("通知日")
                    .font(.subheadline)
                Spacer()
                DatePicker(
                    "",
                    selection: notificationDateBinding,
                    in: lowerBound...upperBound,
                    displayedComponents: .date
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "ja_JP"))
            }

            Text("予定日の\(binding.wrappedValue.totalDaysBefore)日前")
                .font(.caption)
                .foregroundStyle(Palette.inkFaint)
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

        if ruleStates.contains(where: { timing, state in
            availableTimings.contains(timing)
                && state.isOn
                && !isPastTiming(timing, state: state)
                && state.message.count > CharacterLimit.notificationMessage
        }) {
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

        // 同名（予定名＋カテゴリ）のアクティブ予定は1つだけ。canSave で無効化済みだが防御的に確認。
        if activeNameDuplicateExists {
            validationMessage = "同じカテゴリに「\(trimmed)」がすでにあります。別の予定名にしてください。"
            showValidationAlert = true
            return
        }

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
            event.applyEditedImages(imageDatas, isPremium: premiumStore.isUnlocked)

            if let existing = event.notificationRules {
                for rule in existing { modelContext.delete(rule) }
            }
            insertRules(for: event)
            try? modelContext.save()

        case .new, .copyFrom:
            // .copyFrom は元の予定が完了扱いになるため、実質カウントは -1
            let isCopyFrom: Bool = {
                if case .copyFrom = mode { return true }
                return false
            }()
            // 上限判定: 通常は scheduled のみ。定期作成時は scheduled + recurring の合算（HomeView と同基準）。
            let effectiveCount = isNewRecurring
                ? scheduledEvents.count + recurringEvents.count
                : scheduledEvents.count - (isCopyFrom ? 1 : 0)
            if !premiumStore.isUnlocked && effectiveCount >= Self.freeEventLimit {
                showLimitAlert = true
                return
            }
            // 定期予定の発生日は通知時刻を含めて確定する（経過通知・サイクル整合のため）。
            let effectiveDate: Date
            if isWeekly {
                effectiveDate = weeklyNextDate
            } else {
                effectiveDate = isNewRecurring ? combinedDate(scheduledDate, hour: h, minute: m) : scheduledDate
            }
            let event = Event(name: trimmed, category: category, scheduledDate: effectiveDate)
            event.memo = memo
            event.urlString = trimmedURL
            event.amount = amount
            event.notifyHour = h
            event.notifyMinute = m
            event.applyEditedImages(imageDatas, isPremium: premiumStore.isUnlocked)
            if isNewRecurring {
                // 最初から定期予定として作成。anchorDay は選んだ次回予定日の「日」から導出。
                event.status = .recurring
                applyCycle(to: event, anchorDay: Calendar.current.component(.day, from: effectiveDate))
                // seriesID 採番（同名・同カテゴリの seriesID 未設定メンバーも取り込み、履歴分裂を防ぐ）。
                ensureSeriesID(for: event)
            } else if case .copyFrom(let source) = mode {
                // 「次回の予定を作成」(.copyFrom) は元予定のシリーズを引き継ぐ（履歴を統一）。
                event.seriesID = source.seriesID
            }
            modelContext.insert(event)
            insertRules(for: event)
            try? modelContext.save()

        case .recurringEdit(let event):
            // リネーム前にシリーズの同一性を確定させる。
            // seriesID が未設定なら、旧名・同カテゴリの既存メンバー（履歴含む）を
            // 同じ seriesID に取り込んでから名前を変更する → リネームしても履歴が分裂しない。
            ensureSeriesID(for: event)

            event.name = trimmed
            event.category = category
            event.memo = memo
            event.urlString = trimmedURL
            event.amount = amount
            event.notifyHour = h
            event.notifyMinute = m
            applyCycle(to: event, anchorDay: cycleAnchorDay)
            event.applyEditedImages(imageDatas, isPremium: premiumStore.isUnlocked)

            // リネームを同シリーズ全体に反映（過去履歴・次回予定も新しい名前に統一）。
            if let seriesID = event.seriesID {
                let all = (try? modelContext.fetch(FetchDescriptor<Event>())) ?? []
                for member in all where member.seriesID == seriesID && member.name != trimmed {
                    member.name = trimmed
                }
            }

            // anchorDay または intervalMonths が変わったら scheduledDate を再計算
            if isWeekly {
                event.scheduledDate = weeklyNextDate
            } else if cycleAnchorDay != initialAnchorDay || effectiveIntervalMonths != initialIntervalMonths {
                event.scheduledDate = nextOccurrencePreview
            }

            if let existing = event.notificationRules {
                for rule in existing { modelContext.delete(rule) }
            }
            insertRules(for: event)
            try? modelContext.save()

        case .makeRecurring(let event):
            // 既存の scheduled 予定を定期化（その場で .recurring へ変換）。
            // リネーム前にシリーズ同一性を確定（recurringEdit と同じ理由）。
            ensureSeriesID(for: event)

            event.name = trimmed
            event.category = category
            event.memo = memo
            event.urlString = trimmedURL
            event.amount = amount
            event.notifyHour = h
            event.notifyMinute = m
            event.applyEditedImages(imageDatas, isPremium: premiumStore.isUnlocked)

            let effectiveDate = isWeekly ? weeklyNextDate : combinedDate(scheduledDate, hour: h, minute: m)
            event.scheduledDate = effectiveDate          // ユーザーが選んだ次回予定日（毎週は選んだ曜日から算出）
            event.status = .recurring
            applyCycle(to: event, anchorDay: Calendar.current.component(.day, from: effectiveDate))

            if let existing = event.notificationRules {
                for rule in existing { modelContext.delete(rule) }
            }
            insertRules(for: event)
            try? modelContext.save()
        }

        WidgetDataWriter.updateSnapshot(context: modelContext)
        await NotificationPlanner.rebuild(context: modelContext)
        onSaved?()
        dismiss()
    }

    // MARK: - v0.6 定期予定編集ヘルパー

    /// 周期セクション（recurringEdit モード時に表示）
    private var cycleSection: some View {
        Section {
            intervalRow

            if isWeekly {
                weeklyRows
            } else {
                // 繰り返す日（毎回その月の何日に発生するか）
                HStack(spacing: 8) {
                    Text("繰り返す日")
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Menu {
                        Picker("", selection: $cycleAnchorDay) {
                            ForEach(1...31, id: \.self) { day in
                                Text("\(day)").tag(day)
                            }
                        }
                    } label: {
                        cyclePickerLabel(text: "\(cycleAnchorDay)")
                    }
                    Text("日")
                        .foregroundStyle(Palette.ink)
                }
                .padding(.vertical, 4)

                cycleSummaryRow("次回: \(nextOccurrencePreview.formattedYMD())")

                // 周期だけ変更して次回予定が動かないケースだけ、適用タイミングを補足する。
                // （「日」も変えた場合は次回自体が再計算されるため表示しない）
                if showsCycleAppliesAfterNextNote {
                    Text("新しい周期は次回予定（\(nextOccurrencePreview.formattedYMD())）の後から適用されます。")
                        .font(.caption)
                        .foregroundStyle(Palette.inkFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } header: {
            requiredHeader("周期")
        } footer: {
            Text(isWeekly
                 ? Self.weeklyFooterText
                 : "月末日を超える日（例: 毎月31日）は、その月の月末日に自動調整されます")
                .font(.caption)
                .foregroundStyle(Palette.inkFaint)
        }
    }

    /// 新規定期作成（.new + トグルON）/ 既存予定の定期化（.makeRecurring）用の入力。
    /// 月・年単位は「次回の予定日」をフルで選び、その日の「日」を anchorDay として周期を回す。
    /// 毎週は曜日だけを選び、次回の予定日は曜日から決まるためカレンダーを出さない。
    /// （間隔によって下の入力が変わるので、編集画面と同じく間隔を先に置く）
    private var recurringDateAndCycleSection: some View {
        Group {
            Section {
                intervalRow
                if isWeekly {
                    weeklyRows
                }
            } header: {
                requiredHeader("周期")
            } footer: {
                if isWeekly {
                    Text(Self.weeklyFooterText)
                        .font(.caption)
                        .foregroundStyle(Palette.inkFaint)
                }
            }

            if !isWeekly {
                Section {
                    DatePicker("次回の予定日", selection: $scheduledDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .environment(\.locale, Locale(identifier: "ja_JP"))

                    cycleSummaryRow("\(scheduledDate.formattedYMD()) を起点に、\(CycleUnit.intervalLabel(months: effectiveIntervalMonths))ごとに繰り返します")
                } header: {
                    requiredHeader("次回の予定日")
                } footer: {
                    Text("繰り返す日は次回の予定日と同じ\(Calendar.current.component(.day, from: scheduledDate))日です。月末日を超える日は、その月の月末日に自動調整されます。")
                        .font(.caption)
                        .foregroundStyle(Palette.inkFaint)
                }
            }
        }
    }

    // MARK: - 周期の入力部品

    /// 間隔メニューの単位。
    /// 「週」は月数に換算できない（曜日固定で繰り返す）ため、月数で扱う CycleUnit とは分ける。
    private enum CycleChoice: String, CaseIterable, Identifiable {
        case week, month, year

        var id: String { rawValue }

        var label: String {
            switch self {
            case .week:  "週"
            case .month: CycleUnit.month.label
            case .year:  CycleUnit.year.label
            }
        }
    }

    private var cycleChoice: Binding<CycleChoice> {
        Binding(
            get: {
                if isWeeklyCycle { return .week }
                return cycleUnit == .year ? .year : .month
            },
            set: { choice in
                withAnimation(.easeInOut(duration: 0.2)) {
                    switch choice {
                    case .week:
                        isWeeklyCycle = true
                        // 何も選ばれていない状態から始めず、予定日の曜日を初期値にする
                        if cycleWeekdays.isEmpty {
                            cycleWeekdays = WeekdaySet(weekday: Calendar.current.component(.weekday, from: scheduledDate))
                        }
                    case .month:
                        isWeeklyCycle = false
                        cycleUnit = .month
                    case .year:
                        isWeeklyCycle = false
                        cycleUnit = .year
                    }
                }
            }
        )
    }

    /// 間隔（○ヶ月／年ごと、または週ごと）
    private var intervalRow: some View {
        HStack(spacing: 8) {
            Text("間隔")
                .foregroundStyle(Palette.ink)
            Spacer()
            if !isWeekly {
                Menu {
                    Picker("", selection: $cycleIntervalValue) {
                        ForEach(1...12, id: \.self) { value in
                            Text("\(value)").tag(value)
                        }
                    }
                } label: {
                    cyclePickerLabel(text: "\(cycleIntervalValue)")
                }
            }

            Menu {
                Picker("", selection: cycleChoice) {
                    ForEach(CycleChoice.allCases) { choice in
                        Text(choice.label).tag(choice)
                    }
                }
            } label: {
                cyclePickerLabel(text: cycleChoice.wrappedValue.label)
            }
            Text("ごと")
                .foregroundStyle(Palette.ink)
        }
        .padding(.vertical, 4)
    }

    private static let weeklyFooterText = "曜日は複数選べます。「履歴に残す」を ON にすると、過ぎた回が自動で履歴に残ります。"

    /// 毎週の予定の入力（曜日・次回・履歴）
    @ViewBuilder
    private var weeklyRows: some View {
        weekdayButtons

        cycleSummaryRow(
            cycleWeekdays.isEmpty
                ? "曜日を1つ以上選んでください"
                : "\(cycleWeekdays.label) · 次回: \(weeklyNextDate.formattedYMD())"
        )

        Toggle("履歴に残す", isOn: $weeklyKeepsHistory)
            .tint(Palette.ink)
    }

    /// 曜日の複数選択（見た目はカテゴリのチップに揃える）
    private var weekdayButtons: some View {
        HStack(spacing: 0) {
            ForEach(WeekdaySet.displayOrder, id: \.self) { weekday in
                let isSelected = cycleWeekdays.contains(weekday: weekday)
                Button {
                    cycleWeekdays.toggle(weekday: weekday)
                } label: {
                    Text(WeekdaySet.shortName(forWeekday: weekday))
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(isSelected ? .white : Palette.ink)
                        .background(isSelected ? Palette.ink : Palette.surface)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(isSelected ? Color.clear : Palette.lineStrong, lineWidth: 1))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(WeekdaySet.shortName(forWeekday: weekday))曜日")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        // 区切り線が最初のボタンの文字に揃って右にずれるため、行の左端に合わせる
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    private func cycleSummaryRow(_ text: String) -> some View {
        HStack {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 11))
                .foregroundStyle(Palette.inkSoft)
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    /// 選んだ曜日から決まる次回の日付。
    /// 新規作成では、今日の通知時刻を過ぎていれば次の曜日にする。
    private var weeklyNextDate: Date {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: notifyTime)
        let isNew: Bool = {
            if case .new = mode { return true }
            return false
        }()
        return cycleWeekdays.nextDate(
            keeping: isNew ? nil : scheduledDate,
            now: .now,
            hour: comps.hour ?? 9,
            minute: comps.minute ?? 0
        ) ?? scheduledDate
    }

    /// 入力中の周期を event に反映する。週と月・年は排他なので、使わない側は必ず消す。
    private func applyCycle(to event: Event, anchorDay: Int) {
        if isWeekly {
            event.recurringWeekdays = cycleWeekdays
            event.weeklyKeepsHistory = weeklyKeepsHistory
            event.recurringIntervalMonths = nil
            event.recurringAnchorDay = nil
        } else {
            event.recurringWeekdays = nil
            event.weeklyKeepsHistory = false
            event.recurringIntervalMonths = effectiveIntervalMonths
            event.recurringAnchorDay = anchorDay
        }
    }

    /// 「定期を解除」したときに単発として残る日付。
    /// 毎週では入力中の曜日ではなく、保存済みの次回予定がそのまま残る。
    private var unsetRemainingDate: Date {
        isWeekly ? scheduledDate : nextOccurrencePreview
    }

    private func cyclePickerLabel(text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.inkSoft)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Palette.ink.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    /// 周期 + 発生日から「次回発生日」を算出（プレビューと保存時に使用）。
    ///
    /// 挙動:
    /// - `anchorDay` が初期値から変わっていない場合 → 既存の `scheduledDate` を返す
    ///   （= 一覧表示と一致する）
    /// - `anchorDay` が変更された場合 → 今日以降で最初に該当する anchorDay の日付
    ///   （月末日を超える日は月末日にフォールバック）
    ///
    /// 定期予定の seriesID を確定させ、現在の名前・カテゴリが一致する seriesID 未設定の
    /// 既存メンバー（過去履歴・次回予定）を同じ seriesID に取り込む。
    ///
    /// 名前を変更する「前」に呼ぶこと。これにより：
    /// - 初回リネーム時：旧名でまだ揃っている履歴を取り込んでから改名 → 分裂しない
    /// - 既に分裂した既存データ：旧名に戻して保存 → 改名、の2手で履歴が再統一される
    ///
    /// event が既に seriesID を持っていても、同名の未設定メンバーは取り込む（復旧のため）。
    private func ensureSeriesID(for event: Event) {
        let resolvedID = event.seriesID ?? UUID()
        let currentName = event.name
        let currentCategoryID = event.category?.id

        let all = (try? modelContext.fetch(FetchDescriptor<Event>())) ?? []
        for member in all
        where member.seriesID == nil
            && member.name == currentName
            && member.category?.id == currentCategoryID {
            member.seriesID = resolvedID
        }
        event.seriesID = resolvedID
    }

    /// 「周期だけ変更して次回予定が動かない」状態か。
    /// このときだけ「新しい周期は次回予定の後から適用」の補足を出す。
    private var showsCycleAppliesAfterNextNote: Bool {
        guard case .recurringEdit = mode else { return false }
        return effectiveIntervalMonths != initialIntervalMonths && cycleAnchorDay == initialAnchorDay
    }

    private var nextOccurrencePreview: Date {
        let cal = Calendar.current
        let timeComps = cal.dateComponents([.hour, .minute], from: notifyTime)
        let hour = timeComps.hour ?? 9
        let minute = timeComps.minute ?? 0

        if cycleAnchorDay == initialAnchorDay {
            // anchorDay 変更なし → 既存 scheduledDate を採用（時刻だけ最新の notifyTime に）
            var dateComps = cal.dateComponents([.year, .month, .day], from: scheduledDate)
            dateComps.hour = hour
            dateComps.minute = minute
            return cal.date(from: dateComps) ?? scheduledDate
        }

        // anchorDay 変更あり → 既存の次回予定の「年月」を保ったまま、日だけ差し替える
        // （月末超は月末日にクランプ）。例: 次回 7/10 で日を 12 に変更 → 7/12。
        // 結果が過去になる場合のみ、周期分だけ先送りして未来日にする。
        let interval = max(1, effectiveIntervalMonths)
        let now = Date.now
        var base = scheduledDate
        for _ in 0..<240 {
            var comps = cal.dateComponents([.year, .month], from: base)
            let maxDay = cal.range(of: .day, in: .month, for: base)?.count ?? 31
            comps.day = min(cycleAnchorDay, maxDay)
            comps.hour = hour
            comps.minute = minute
            if let candidate = cal.date(from: comps), candidate > now {
                return candidate
            }
            base = cal.date(byAdding: .month, value: interval, to: base) ?? base
        }
        return scheduledDate
    }

    /// 定期を解除: .recurring → .scheduled 化。次回予定はそのまま単発として残す。
    private func unsetRecurring() async {
        guard case .recurringEdit(let event) = mode else { return }

        event.status = .scheduled
        event.recurringIntervalMonths = nil
        event.recurringAnchorDay = nil
        event.recurringWeekdays = nil
        event.weeklyKeepsHistory = false
        event.recurringSourceID = nil
        // scheduledDate はそのまま（次回予定として通常予定で残す）

        try? modelContext.save()

        WidgetDataWriter.updateSnapshot(context: modelContext)
        await NotificationPlanner.rebuild(context: modelContext)
        onSaved?()
        dismiss()
    }

    /// 日付（年月日）に通知時刻（時分）を合成した Date を返す。
    /// 定期予定の scheduledDate は時刻まで確定させたいときに使う。
    private func combinedDate(_ date: Date, hour: Int, minute: Int) -> Date {
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: date)
        comps.hour = hour
        comps.minute = minute
        return cal.date(from: comps) ?? date
    }

    private func insertRules(for event: Event) {
        for timing in availableTimings {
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
    /// 当日予定のとき「当日」通知を自動 ON にした印（未来日へ戻したら復元するため）
    var autoEnabled: Bool = false

    var totalDaysBefore: Int {
        customMonths * 30 + customDays
    }
}

func defaultRuleStates(name: String = "") -> [NotificationTiming: RuleState] {
    var states: [NotificationTiming: RuleState] = [:]
    for timing in NotificationTiming.allCases {
        let isOn = timing == .dayBefore || timing == .weekBefore
        states[timing] = RuleState(isOn: isOn, message: defaultNotificationMessage(for: timing, name: name), customDays: 2)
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
