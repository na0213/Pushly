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
    @State private var showMakeRecurring = false
    @State private var showNextEventCreator = false
    @State private var showEditCreator = false
    @State private var suggestedNextDate: Date?
    @State private var showDeleteAlert = false
    @State private var showLimitAlert = false
    @State private var showPremiumView = false
    @State private var showImageFullScreen = false
    @State private var fullScreenIndex: Int = 0
    @State private var showCreateFromHistory = false
    @State private var imageToDeleteIndex: Int?
    @State private var completionSaveError: String?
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
                    if shouldShowDetailCard {
                        detailCard
                    }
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

                        if !isRecurring {
                            Button {
                                showMakeRecurring = true
                            } label: {
                                Label("定期予定にする", systemImage: "arrow.triangle.2.circlepath")
                            }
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
        .sheet(isPresented: $showMakeRecurring) {
            NavigationStack {
                EventCreatorView(makeRecurring: event, onSaved: {
                    showMakeRecurring = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        dismiss()
                    }
                })
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showMakeRecurring = false } label: {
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
                case .justFinish:
                    completeAndDismiss()
                }
            }
        }
        .alert("履歴に保存できませんでした", isPresented: completionSaveErrorBinding) {
            Button("OK", role: .cancel) { completionSaveError = nil }
        } message: {
            Text(completionSaveError ?? "")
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
        isRecurring || (isCompleted && (event.recurringIntervalMonths != nil || event.recurringWeekdays != nil))
    }

    private var countdownLabel: String {
        if daysLeft > 0 { "あと" }
        else if daysLeft == 0 { "今日" }
        else { "経過" }
    }

    /// 予定名の文字数に応じてフォントサイズを段階調整（最大40文字でも見切れないように）
    private var heroNameFontSize: CGFloat {
        switch event.name.count {
        case 0...14:  return 24
        case 15...26: return 20
        case 27...34: return 18
        default:      return 16
        }
    }

    private var heroCard: some View {
        let tint = categoryColor(from: event.category?.hexColor ?? "#888888")
        return VStack(alignment: .leading, spacing: 16) {
            // アイブロウ（カテゴリ + 定期バッジ）を横幅いっぱいの上段に
            HStack(spacing: 6) {
                Circle()
                    .fill(tint)
                    .frame(width: 9, height: 9)
                Text(event.category?.name ?? "")
                    .font(.system(size: 12, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.inkSoft)

                if isRecurringRelated && !isRecurring {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 9, weight: .bold))
                        Text("定期")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Palette.inkSoft)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.05))
                    .clipShape(Capsule())
                }

                Spacer(minLength: 0)
            }

            // 下段: 左に予定名+日付、右に大きな日数（当初デザイン）
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(event.name)
                        .font(.system(size: heroNameFontSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(3)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 7) {
                        Image(systemName: "calendar")
                            .font(.system(size: 12, weight: .semibold))
                        Text(event.scheduledDate.formattedYMD())
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundStyle(Palette.inkSoft)
                }

                Spacer(minLength: 8)

                countdownBlock
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background {
            ZStack {
                Palette.surface
                // カテゴリ色のグラデーションを大きな数字の背後（右上）に敷く
                Circle()
                    .fill(tint)
                    .frame(width: 240, height: 240)
                    .blur(radius: 72)
                    .opacity(0.28)
                    .offset(x: 96, y: -38)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Palette.line, lineWidth: 1)
        )
        .shadow(color: Palette.ink.opacity(0.06), radius: 20, x: 0, y: 8)
    }

    /// 右側の大きな日数ブロック（完了済はチェックマーク表示）
    @ViewBuilder
    private var countdownBlock: some View {
        let tint = categoryColor(from: event.category?.hexColor ?? "#888888")
        if isCompleted {
            VStack(alignment: .trailing, spacing: 4) {
                Text("完了")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.inkFaint)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(tint)
                if let completedAt = event.completedAt {
                    Text(completedAt.formattedYMD())
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.inkFaint)
                }
            }
            .fixedSize()
        } else {
            VStack(alignment: .trailing, spacing: 0) {
                Text(countdownLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.inkSoft)
                Text("\(abs(daysLeft))")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .monospacedDigit()
                if daysLeft != 0 {
                    Text("日")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            .fixedSize()
        }
    }

    // MARK: - Notification Card

    private var notificationCard: some View {
        let enabledRules = (event.notificationRules ?? [])
            .filter(\.isEnabled)
            .sorted { $0.timing.daysBefore(custom: $0.customDaysBefore) > $1.timing.daysBefore(custom: $1.customDaysBefore) }

        return Group {
            if !enabledRules.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("通知")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.inkFaint)
                            .textCase(.uppercase)

                        Spacer()

                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 10))
                            Text(notifyTimeText)
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(Palette.inkSoft)
                    }

                    ForEach(enabledRules, id: \.id) { rule in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(categoryColor(from: event.category?.hexColor ?? "#888888"))
                                .padding(.top, 3)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(customTimingLabel(for: rule))
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                if !rule.message.isEmpty {
                                    Text(rule.message)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Palette.inkSoft)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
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

    /// 予定共通の通知時刻（例: 9:00）。
    private var notifyTimeText: String {
        String(format: "%d:%02d", event.notifyHour, event.notifyMinute)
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

    /// 毎週の予定の履歴で、代わりに画像を見せる元の毎週の予定（履歴には画像をコピーしないため）
    private var weeklyImageSource: Event? {
        WeeklyHistoryImages.source(for: event, among: recurringEvents)
    }

    @ViewBuilder
    private var imageCard: some View {
        let isBorrowed = weeklyImageSource != nil
        let images = (weeklyImageSource ?? event).allImages.compactMap { UIImage(data: $0) }
        if !images.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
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

                                // 履歴詳細でのみ画像削除ボタンを表示。
                                // 毎週の予定から借りて見せている画像は、消すと元の予定の画像まで消えるため出さない
                                if isCompleted && !isBorrowed {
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

                if isBorrowed {
                    Text("毎週の予定に付けている画像です")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkFaint)
                        .padding(.leading, 4)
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

    private var shouldShowDetailCard: Bool {
        !event.memo.isEmpty
            || !event.urlString.isEmpty
            || event.amount != nil
    }

    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !event.memo.isEmpty {
                detailRow(label: "メモ") {
                    SelectableText(text: event.memo)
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

            if let amount = event.amount {
                detailRow(label: "金額") {
                    Text("¥\(amount as NSDecimalNumber)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                }
            }
        }
        .padding(16)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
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

    private var completionSaveErrorBinding: Binding<Bool> {
        Binding(
            get: { completionSaveError != nil },
            set: { if !$0 { completionSaveError = nil } }
        )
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

    @discardableResult
    private func completeEvent() -> Bool {
        event.status = .completed
        // 終了日の記録方針：min(予定日, 今日)
        // - 予定日を過ぎてから終了した場合は予定日を記録（毎日見るアプリではないため、後日まとめて終了するケースを正しく履歴に反映）
        // - 予定日より前に終了した場合は今日を記録（未来日付になる不自然さを回避）
        event.completedAt = min(event.scheduledDate, .now)
        do {
            try modelContext.save()
        } catch {
            completionSaveError = error.localizedDescription
            return false
        }
        WidgetDataWriter.updateSnapshot(context: modelContext)
        // 完了に伴い、この予定の通知除去＋経過通知の登録を一括で reconcile する。
        Task { await NotificationPlanner.rebuild(context: modelContext) }
        return true
    }

    private func completeAndDismiss() {
        guard completeEvent() else { return }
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
        guard completeEvent() else { return }  // .completed にして completedAt を確定させる

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            dismiss()
        }
    }

    // MARK: - Complete Button

    private var completeButton: some View {
        Button {
            showCompletionSheet = true
        } label: {
            Text("予定を終了する")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(Palette.ink)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - v0.6 Phase 4 履歴詳細用 UI

    /// completedAt から fireDate までの月数（経過通知文言用）
    private var elapsedNotificationMonths: Int? {
        guard let fireDate = event.elapsedNotificationFireDate,
              let completedAt = event.completedAt else { return nil }
        let cal = Calendar.current
        let comps = cal.dateComponents(
            [.month],
            from: cal.startOfDay(for: completedAt),
            to: cal.startOfDay(for: fireDate)
        )
        return max(1, comps.month ?? 1)
    }

    /// 定期予定の周期・発生日を表示する閲覧用カード（.recurring の時のみ表示）
    private var recurringInfoCard: some View {
        let cycleText: String = {
            if let weekdays = event.recurringWeekdays { return weekdays.label }
            guard let months = event.recurringIntervalMonths,
                  let day = event.recurringAnchorDay else { return "—" }
            return "\(CycleUnit.intervalLabel(months: months))ごと · 毎月\(day)日"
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
                // 「次回」は発生日。通知時刻は編集画面で確認でき、1日前ルール等では
                // 実際の発火が前日になり誤読を招くため、ここは日付のみ表示する。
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
            // 半年後など忘れた頃に届くため、日付に加えて時刻も示す
            f.dateFormat = "yyyy.MM.dd HH:mm"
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
