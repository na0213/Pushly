import SwiftUI
import SwiftData

struct EventDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var event: Event

    @Query(filter: #Predicate<Event> { $0.statusRaw == "scheduled" })
    private var scheduledEvents: [Event]

    /// 同名・同カテゴリのアクティブな定期予定（履歴で「定期スケジュール有効」判定に使用）
    @Query(filter: #Predicate<Event> { $0.statusRaw == "recurring" })
    private var recurringEvents: [Event]

    @State private var showCompletionSheet = false
    @State private var showRecurringDuplicateAlert = false
    @State private var pendingRecurring: PendingRecurring?
    @State private var showNextEventCreator = false
    @State private var showEditCreator = false
    @State private var suggestedNextDate: Date?
    @State private var showDeleteAlert = false
    @State private var showAmountEditor = false
    @State private var amountText = ""
    @State private var showLimitAlert = false
    @State private var showPremiumView = false
    @State private var showImageFullScreen = false
    @State private var fullScreenIndex: Int = 0
    @State private var showCreateFromHistory = false
    @State private var showMemoEditor = false
    @State private var memoEditText = ""
    @State private var imageToDeleteIndex: Int?
    @State private var premiumStore = PremiumStore.shared

    private static let freeEventLimit = 5

    private var isCompleted: Bool { event.status == .completed }
    private var isRecurring: Bool { event.status == .recurring }

    /// この履歴と同じシリーズ（名前 + カテゴリ）のアクティブな定期予定があるか
    private var matchingActiveRecurring: Event? {
        let categoryID = event.category?.id
        return recurringEvents.first {
            $0.name == event.name && $0.category?.id == categoryID
        }
    }

    private var daysLeft: Int { event.scheduledDate.daysFromNow }

    private var countdownLabel: String {
        if daysLeft > 0 { "あと" }
        else if daysLeft == 0 { "今日" }
        else { "経過" }
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 16) {
                    heroCard
                    if isRecurring {
                        recurringInfoCard
                    }
                    if !isCompleted {
                        notificationCard
                    }
                    if isCompleted, event.elapsedNotificationFireDate != nil {
                        elapsedNotificationCard
                    }
                    imageCard
                    detailCard
                    if !isCompleted && !isRecurring {
                        completeButton
                    }
                    if isCompleted {
                        if matchingActiveRecurring != nil {
                            activeRecurringInfoCard
                        } else {
                            createFromHistoryButton
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle(isCompleted ? "完了した予定" : "予定の詳細")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isCompleted {
                    Button(role: .destructive) {
                        showDeleteAlert = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 14))
                            .foregroundStyle(.red)
                    }
                } else {
                    Menu {
                        Button {
                            showEditCreator = true
                        } label: {
                            Label("編集", systemImage: "pencil")
                        }

                        Button(role: .destructive) {
                            showDeleteAlert = true
                        } label: {
                            Label("削除", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.ink)
                    }
                }
            }
        }
        .sheet(isPresented: $showEditCreator) {
            NavigationStack {
                // 防御策: .recurring を `.edit` モードで開くと日付ピッカーが出てサイクル整合性が壊れるため、
                // 必ず recurringEdit モードに振り分ける（通常はホームから直接そちらへ遷移する）
                Group {
                    if isRecurring {
                        EventCreatorView(editingRecurring: event)
                    } else {
                        EventCreatorView(event: event)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showEditCreator = false } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.inkSoft)
                        }
                    }
                }
            }
            .interactiveDismissDisabled()
        }
        .alert(isRecurring ? "この定期予定を削除しますか？" : "この予定を削除しますか？", isPresented: $showDeleteAlert) {
            Button("削除", role: .destructive) { deleteEvent() }
            Button("キャンセル", role: .cancel) {}
        } message: {
            if isRecurring {
                Text("通知も取り消され、今後の自動作成も停止します。完全に削除されて復元できません（すでに完了した履歴は残ります）。")
            } else {
                Text("通知も取り消されます。完全に削除されて復元できません。")
            }
        }
        .alert("この画像を削除しますか？", isPresented: deleteImageAlertBinding) {
            Button("削除", role: .destructive) {
                if let idx = imageToDeleteIndex {
                    deleteImage(at: idx)
                }
                imageToDeleteIndex = nil
            }
            Button("キャンセル", role: .cancel) {
                imageToDeleteIndex = nil
            }
        } message: {
            Text("完全に削除されて復元できません。")
        }
        .alert("予定の上限に達しました", isPresented: $showLimitAlert) {
            Button("プレミアムを見る") { showPremiumView = true }
            Button("閉じる", role: .cancel) {}
        } message: {
            Text("無料プランでは予定は\(Self.freeEventLimit)件までです。プレミアムにアップグレードすると無制限に登録できます。")
        }
        .alert("同名の定期予定があります", isPresented: $showRecurringDuplicateAlert) {
            Button("このまま登録", role: .destructive) {
                if let pending = pendingRecurring {
                    completeAndRegisterRecurring(
                        intervalMonths: pending.intervalMonths,
                        anchorDay: pending.anchorDay
                    )
                }
                pendingRecurring = nil
            }
            Button("キャンセル", role: .cancel) { pendingRecurring = nil }
        } message: {
            Text("「\(event.name)」の定期予定はすでに存在します。重複して登録すると、今後の予定が二重に作成されます。")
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
        .sheet(isPresented: $showCompletionSheet) {
            CompletionSheet(event: event) { choice in
                showCompletionSheet = false
                switch choice {
                case .createNext:
                    // 現在のイベントが完了で-1、新規作成で+1 → 実質±0
                    // なので現在の件数のままで判定
                    if !premiumStore.isUnlocked && scheduledEvents.count > Self.freeEventLimit {
                        showLimitAlert = true
                        return
                    }
                    suggestedNextDate = .now
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showNextEventCreator = true
                    }
                case .elapsedNotification(let intervalMonths):
                    completeWithElapsedNotification(intervalMonths: intervalMonths)
                case .registerAsRecurring(let intervalMonths, let anchorDay):
                    // 同名・同カテゴリの定期がすでにあれば、二重生成を防ぐため確認する
                    if recurringDuplicateExists {
                        pendingRecurring = PendingRecurring(intervalMonths: intervalMonths, anchorDay: anchorDay)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showRecurringDuplicateAlert = true
                        }
                    } else {
                        completeAndRegisterRecurring(intervalMonths: intervalMonths, anchorDay: anchorDay)
                    }
                case .justFinish:
                    completeAndDismiss()
                }
            }
        }
        .sheet(isPresented: $showNextEventCreator) {
            NavigationStack {
                EventCreatorView(copyingFrom: event, suggestedDate: suggestedNextDate, onSaved: {
                    completeEvent()
                    showNextEventCreator = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        dismiss()
                    }
                })
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showNextEventCreator = false } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.inkSoft)
                        }
                    }
                }
            }
            .interactiveDismissDisabled()
        }
        // 完了済予定から新規予定を作成（履歴詳細から呼ぶ）
        .sheet(isPresented: $showCreateFromHistory) {
            NavigationStack {
                EventCreatorView(copyingFrom: event, suggestedDate: nil, onSaved: {
                    showCreateFromHistory = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        dismiss()
                    }
                })
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showCreateFromHistory = false } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.inkSoft)
                        }
                    }
                }
            }
            .interactiveDismissDisabled()
        }
        .task {
            await premiumStore.checkEntitlement()
        }
    }

    // MARK: - Hero Card

    /// 定期関連の予定か（status が .recurring もしくは過去に定期由来の completed）
    private var isRecurringRelated: Bool {
        isRecurring || (isCompleted && event.recurringIntervalMonths != nil)
    }

    private var heroCard: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(categoryColor(from: event.category?.hexColor ?? "#888888"))
                        .frame(width: 8, height: 8)
                    Text(event.category?.name ?? "")
                        .font(.system(size: 10, weight: .medium))
                        .textCase(.uppercase)
                        .foregroundStyle(.white.opacity(0.6))

                    if isRecurringRelated {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 8, weight: .bold))
                            Text("定期")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.white.opacity(0.15))
                        .clipShape(Capsule())
                    }
                }

                Text(event.name)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)

                Text(event.scheduledDate.formattedYMD())
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
            }

            Spacer()

            if isCompleted {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("完了")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.white.opacity(0.7))
                    if let completedAt = event.completedAt {
                        Text(completedAt.formattedYMD())
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                }
            } else {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(countdownLabel)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                    Text("\(abs(daysLeft))")
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    if daysLeft != 0 {
                        Text("日")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background {
            ZStack {
                Color(red: 0.078, green: 0.078, blue: 0.102)

                if let hex = event.category?.hexColor {
                    Circle()
                        .fill(categoryColor(from: hex))
                        .frame(width: 200, height: 200)
                        .blur(radius: 60)
                        .opacity(0.45)
                        .offset(x: 80, y: -30)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - Notification Card

    private var notificationCard: some View {
        let enabledRules = (event.notificationRules ?? [])
            .filter(\.isEnabled)
            .sorted { $0.timing.daysBefore(custom: $0.customDaysBefore) > $1.timing.daysBefore(custom: $1.customDaysBefore) }

        return Group {
            if !enabledRules.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("通知")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.inkFaint)
                        .textCase(.uppercase)

                    ForEach(enabledRules, id: \.id) { rule in
                        HStack(spacing: 10) {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(categoryColor(from: event.category?.hexColor ?? "#888888"))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(customTimingLabel(for: rule))
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Palette.ink)
                                if !rule.message.isEmpty {
                                    Text(rule.message)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Palette.inkSoft)
                                }
                            }

                            Spacer()
                        }
                    }
                }
                .padding(16)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
            }
        }
    }

    private func customTimingLabel(for rule: NotificationRule) -> String {
        guard rule.timing == .custom, let days = rule.customDaysBefore else {
            return rule.timing.label
        }
        let cal = Calendar.current
        guard let notifyDate = cal.date(byAdding: .day, value: -days, to: event.scheduledDate) else {
            return "カスタム（\(days)日前）"
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "M月d日"
        return "カスタム（\(formatter.string(from: notifyDate))・\(days)日前）"
    }

    // MARK: - Image Card

    @ViewBuilder
    private var imageCard: some View {
        let images = event.allImages.compactMap { UIImage(data: $0) }
        if !images.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(images.enumerated()), id: \.offset) { index, uiImage in
                        ZStack(alignment: .topTrailing) {
                            Button {
                                fullScreenIndex = index
                                showImageFullScreen = true
                            } label: {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 160, height: 160)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
                            }
                            .buttonStyle(.plain)

                            // 履歴詳細でのみ画像削除ボタンを表示
                            if isCompleted {
                                Button {
                                    imageToDeleteIndex = index
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 22))
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.6))
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .fullScreenCover(isPresented: $showImageFullScreen) {
                ImageGalleryFullScreenView(images: images, startIndex: fullScreenIndex) {
                    showImageFullScreen = false
                }
            }
        }
    }

    // MARK: - Detail Card

    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isCompleted {
                // 完了済予定: 空メモでもインライン編集できるように常時表示
                memoRow
            } else if !event.memo.isEmpty {
                detailRow(label: "メモ") {
                    Text(event.memo)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.ink)
                }
            }

            if !event.urlString.isEmpty {
                detailRow(label: "URL") {
                    if let url = URL(string: event.urlString),
                       let scheme = url.scheme,
                       ["http", "https"].contains(scheme) {
                        Link(event.urlString, destination: url)
                            .font(.system(size: 14))
                            .lineLimit(1)
                    } else {
                        Text(event.urlString)
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                    }
                }
            }

            amountRow
        }
        .padding(16)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    private var amountRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("金額")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)

            if showAmountEditor {
                HStack {
                    Text("¥")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.inkSoft)
                    TextField("0", text: $amountText)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .keyboardType(.numberPad)
                        .foregroundStyle(Palette.ink)
                    Button("保存") {
                        saveAmount()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                }
            } else {
                Button {
                    amountText = event.amount.map { "\($0 as NSDecimalNumber)" } ?? ""
                    showAmountEditor = true
                } label: {
                    HStack(spacing: 6) {
                        if let amount = event.amount {
                            Text("¥\(amount as NSDecimalNumber)")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.ink)
                        } else {
                            Text("金額を入力")
                                .font(.system(size: 14))
                                .foregroundStyle(Palette.inkFaint)
                        }
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.inkFaint)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// メモのインライン編集行（履歴詳細用）
    private var memoRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("メモ")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)

            if showMemoEditor {
                VStack(alignment: .trailing, spacing: 8) {
                    TextField("メモを入力", text: $memoEditText, axis: .vertical)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(3...8)

                    HStack(spacing: 12) {
                        Button("キャンセル") {
                            showMemoEditor = false
                        }
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.inkSoft)

                        Button("保存") {
                            saveMemo()
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    }
                }
            } else {
                Button {
                    memoEditText = event.memo
                    showMemoEditor = true
                } label: {
                    HStack(alignment: .top, spacing: 6) {
                        if event.memo.isEmpty {
                            Text("メモを入力")
                                .font(.system(size: 14))
                                .foregroundStyle(Palette.inkFaint)
                        } else {
                            Text(event.memo)
                                .font(.system(size: 14))
                                .foregroundStyle(Palette.ink)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.inkFaint)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func saveMemo() {
        event.memo = memoEditText
        do {
            try modelContext.save()
        } catch {
            #if DEBUG
            print("Failed to save memo: \(error)")
            #endif
        }
        WidgetDataWriter.updateSnapshot(context: modelContext)
        showMemoEditor = false
    }

    /// 指定インデックスの画像を削除（履歴詳細用）
    private func deleteImage(at index: Int) {
        var images = event.allImages
        guard index >= 0, index < images.count else { return }
        images.remove(at: index)
        event.setImages(images)
        do {
            try modelContext.save()
        } catch {
            #if DEBUG
            print("Failed to delete image: \(error)")
            #endif
        }
        WidgetDataWriter.updateSnapshot(context: modelContext)
    }

    private var deleteImageAlertBinding: Binding<Bool> {
        Binding(
            get: { imageToDeleteIndex != nil },
            set: { if !$0 { imageToDeleteIndex = nil } }
        )
    }

    private func saveAmount() {
        if let value = Int(amountText), value > 0 {
            event.amount = Decimal(value)
        } else {
            event.amount = nil
        }
        do {
            try modelContext.save()
        } catch {
            #if DEBUG
            print("Failed to save amount: \(error)")
            #endif
        }
        WidgetDataWriter.updateSnapshot(context: modelContext)
        showAmountEditor = false
    }

    private func detailRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Delete

    private func deleteEvent() {
        modelContext.delete(event)
        try? modelContext.save()
        WidgetDataWriter.updateSnapshot(context: modelContext)
        Task { await NotificationPlanner.rebuild(context: modelContext) }
        dismiss()
    }

    // MARK: - Complete

    private func completeEvent() {
        event.status = .completed
        // 終了日の記録方針：min(予定日, 今日)
        // - 予定日を過ぎてから終了した場合は予定日を記録（毎日見るアプリではないため、後日まとめて終了するケースを正しく履歴に反映）
        // - 予定日より前に終了した場合は今日を記録（未来日付になる不自然さを回避）
        event.completedAt = min(event.scheduledDate, .now)
        try? modelContext.save()
        WidgetDataWriter.updateSnapshot(context: modelContext)
        // 完了に伴い、この予定の通知除去＋経過通知の登録を一括で reconcile する。
        Task { await NotificationPlanner.rebuild(context: modelContext) }
    }

    private func completeAndDismiss() {
        completeEvent()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            dismiss()
        }
    }

    // MARK: - v0.6 完了オプション (Phase 2)

    /// 02 経過通知: 「完了日（記録される実施日）+ 指定月数」を発火日として設定し、完了する。
    /// 基準は completeEvent() が記録する completedAt と同じ `min(予定日, 今日)`。
    /// これにより「前回（=実施日）から○ヶ月」の文言と実際の発火日が一致する
    /// （過去日を後から完了したケースでも、今日基準ではなく実施日基準で○ヶ月後になる）。
    private func completeWithElapsedNotification(intervalMonths: Int) {
        let cal = Calendar.current
        let baseDate = min(event.scheduledDate, .now)
        guard let fireDate = cal.date(byAdding: .month, value: intervalMonths, to: baseDate) else {
            completeAndDismiss()
            return
        }
        let fireAt = cal.date(
            bySettingHour: event.notifyHour,
            minute: event.notifyMinute,
            second: 0,
            of: fireDate
        ) ?? fireDate

        event.elapsedNotificationFireDate = fireAt
        // completeEvent() が save 後に NotificationPlanner.rebuild を呼び、
        // 経過通知（elapsedNotificationFireDate）も一括で登録される。
        completeEvent()  // .completed にして completedAt を確定させる

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            dismiss()
        }
    }

    /// 03 定期予定として登録: 元の予定を完了させ、同設定で .recurring テンプレートを新規作成。
    /// 次回発生日は (今 + intervalMonths) の anchorDay (月末超は月末日にフォールバック)。
    /// 自動完了+再作成ロジックは Phase 3 で実装。
    /// 同名・同カテゴリのアクティブな定期予定が既に存在するか（自分自身は除外）。
    private var recurringDuplicateExists: Bool {
        recurringEvents.contains {
            $0.id != event.id
                && $0.name == event.name
                && $0.category?.id == event.category?.id
        }
    }

    private func completeAndRegisterRecurring(intervalMonths: Int, anchorDay: Int) {
        let nextDate = nextRecurringDate(intervalMonths: intervalMonths, anchorDay: anchorDay)

        // シリーズの安定した同一性を採番（元の完了予定が第1サイクルになる）。
        // 既に seriesID を持っていれば再利用。
        let seriesID = event.seriesID ?? UUID()
        event.seriesID = seriesID

        // 同名・同カテゴリで seriesID 未設定の既存メンバー（過去の単発履歴など）も
        // 同じ seriesID に取り込む。これをしないと「以前 単発で完了した同名予定」と
        // 「今 定期登録した予定」が履歴で別シリーズに分裂する。
        let categoryID = event.category?.id
        if let all = try? modelContext.fetch(FetchDescriptor<Event>()) {
            for member in all
            where member.seriesID == nil
                && member.name == event.name
                && member.category?.id == categoryID {
                member.seriesID = seriesID
            }
        }

        let template = Event(name: event.name, category: event.category, scheduledDate: nextDate)
        template.status = .recurring
        template.seriesID = seriesID
        template.memo = event.memo
        template.urlString = event.urlString
        template.amount = event.amount
        template.notifyHour = event.notifyHour
        template.notifyMinute = event.notifyMinute
        template.recurringIntervalMonths = intervalMonths
        template.recurringAnchorDay = anchorDay
        template.setImages(premiumStore.isUnlocked ? event.allImages : [])
        modelContext.insert(template)

        // 通知ルールをコピー
        if let rules = event.notificationRules {
            for rule in rules {
                let copy = NotificationRule(
                    timing: rule.timing,
                    message: rule.message,
                    customDaysBefore: rule.customDaysBefore
                )
                copy.isEnabled = rule.isEnabled
                copy.event = template
                modelContext.insert(copy)
            }
        }

        try? modelContext.save()
        completeAndDismiss()
    }

    /// 次回発生日を算出。anchorDay が対象月の日数を超えていれば月末日にフォールバック。
    private func nextRecurringDate(intervalMonths: Int, anchorDay: Int) -> Date {
        let cal = Calendar.current
        guard let advanced = cal.date(byAdding: .month, value: intervalMonths, to: .now) else { return .now }
        var comps = cal.dateComponents([.year, .month], from: advanced)
        let maxDay = cal.range(of: .day, in: .month, for: advanced)?.count ?? 31
        comps.day = min(anchorDay, maxDay)
        comps.hour = event.notifyHour
        comps.minute = event.notifyMinute
        return cal.date(from: comps) ?? advanced
    }

    // MARK: - Complete Button

    private var completeButton: some View {
        Button {
            showCompletionSheet = true
        } label: {
            Text("予定を終了する")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Palette.ink)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.top, 8)
    }

    // MARK: - v0.6 Phase 4 履歴詳細用 UI

    /// completedAt から fireDate までの月数（経過通知文言用）
    private var elapsedNotificationMonths: Int? {
        guard let fireDate = event.elapsedNotificationFireDate,
              let completedAt = event.completedAt else { return nil }
        let comps = Calendar.current.dateComponents([.month], from: completedAt, to: fireDate)
        return max(1, comps.month ?? 1)
    }

    /// 定期予定の周期・発生日を表示する閲覧用カード（.recurring の時のみ表示）
    private var recurringInfoCard: some View {
        let cycleText: String = {
            guard let months = event.recurringIntervalMonths,
                  let day = event.recurringAnchorDay else { return "—" }
            return "\(months)ヶ月ごと · 毎月\(day)日"
        }()

        return HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 18))
                .foregroundStyle(Palette.inkSoft)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text("周期")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.inkFaint)
                    .textCase(.uppercase)
                Text(cycleText)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Text("次回: \(event.scheduledDate.formattedYMD())")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.inkSoft)
            }

            Spacer()
        }
        .padding(16)
        .cardStyle()
    }

    /// 経過通知の発火予定/済を示すカード（完了済予定で elapsedNotificationFireDate がある時のみ表示）
    private var elapsedNotificationCard: some View {
        let fireDate = event.elapsedNotificationFireDate
        let hasFired = (fireDate.map { $0 <= .now }) ?? false
        let formatter: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "ja_JP")
            f.dateFormat = "yyyy.MM.dd"
            return f
        }()
        let dateText = fireDate.map { formatter.string(from: $0) } ?? "—"
        let monthsText = elapsedNotificationMonths.map { "\($0)" } ?? "〇"

        return HStack(spacing: 12) {
            Image(systemName: hasFired ? "bell.badge.fill" : "bell.badge")
                .font(.system(size: 18))
                .foregroundStyle(Palette.inkSoft)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text("経過通知")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.inkFaint)
                    .textCase(.uppercase)
                Text("\(dateText) に\(hasFired ? "通知済" : "通知予定")")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Text("「前回から\(monthsText)ヶ月経ちました」と通知します")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.inkSoft)
            }

            Spacer()
        }
        .padding(16)
        .cardStyle()
    }

    /// 同名のアクティブな定期予定がある場合のお知らせカード
    /// （新規予定ボタンを置き換えて、重複作成を防ぐ）
    private var activeRecurringInfoCard: some View {
        let nextDateText = matchingActiveRecurring
            .map { $0.scheduledDate.formattedYMD() }
            ?? "—"

        return HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 18))
                .foregroundStyle(Palette.inkSoft)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text("定期スケジュール有効")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.inkFaint)
                    .textCase(.uppercase)
                Text("次回: \(nextDateText)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Text("自動的に次回予定が作成されます。手動で予定を追加すると重複するため、ここから新規作成はできません。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.inkSoft)
            }

            Spacer()
        }
        .padding(16)
        .cardStyle()
    }

    /// 完了済予定から新規予定を作成するボタン（履歴詳細から「もう一度」用）
    private var createFromHistoryButton: some View {
        Button {
            showCreateFromHistory = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                Text("新しい予定として作成")
                    .font(.system(size: 16, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Palette.ink)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.top, 8)
    }
}

// MARK: - 定期予定の重複確認用

private struct PendingRecurring {
    let intervalMonths: Int
    let anchorDay: Int
}
