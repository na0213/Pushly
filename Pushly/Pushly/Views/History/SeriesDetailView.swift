import SwiftUI
import SwiftData
import Charts

struct SeriesDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let seriesID: UUID?
    let seriesName: String
    let categoryID: UUID?

    @Query(sort: \Event.scheduledDate, order: .reverse)
    private var allEvents: [Event]

    @State private var showEventCreator = false
    @State private var showSeriesDeleteAlert = false

    private var seriesEvents: [Event] {
        // seriesID があれば安定したIDで同一性を判定（リネームしても揃う）。
        // 無い単発予定は従来どおり名前＋カテゴリでフィルタ。
        if let seriesID {
            return allEvents.filter { $0.seriesID == seriesID }
        }
        return allEvents.filter { $0.name == seriesName && $0.category?.id == categoryID }
    }

    private var completedEvents: [Event] {
        seriesEvents.filter { $0.status == .completed }
    }

    private var scheduledEvents: [Event] {
        seriesEvents.filter { $0.status == .scheduled }
    }

    /// アクティブな定期予定（同シリーズ）
    private var recurringSeriesEvents: [Event] {
        seriesEvents.filter { $0.status == .recurring }
    }

    /// 次回予定（または定期予定）が動いている = 新規作成ボタンを抑制すべき状態
    private var hasActiveUpcoming: Bool {
        !scheduledEvents.isEmpty || !recurringSeriesEvents.isEmpty
    }

    private var latestCompletedEvent: Event? {
        completedEvents.sorted { $0.scheduledDate < $1.scheduledDate }.last
    }

    private var categoryHex: String {
        seriesEvents.first?.category?.hexColor ?? "#888888"
    }

    private var categoryName: String {
        seriesEvents.first?.category?.name ?? "未分類"
    }

    // MARK: - Stats

    private var completedCount: Int { completedEvents.count }

    private var averageIntervalMonths: Double? {
        let sorted = completedEvents.sorted { $0.scheduledDate < $1.scheduledDate }
        guard sorted.count >= 2 else { return nil }
        let first = sorted.first!.scheduledDate
        let last = sorted.last!.scheduledDate
        let days = Calendar.current.dateComponents([.day], from: first, to: last).day ?? 0
        guard days > 0 else { return nil }
        let intervals = Double(sorted.count - 1)
        return (Double(days) / intervals) / 30.44
    }

    /// 平均間隔の表示。1ヶ月未満（毎週の予定など）は「0.2 ヶ月」だと読み取れないため日数にする。
    private func averageIntervalText(months: Double) -> String {
        if months < 1 {
            return "\(Int((months * 30.44).rounded())) 日"
        }
        return String(format: "%.1f ヶ月", months)
    }

    private var eventsWithAmount: [Event] {
        completedEvents.filter { $0.amount != nil && $0.amount! > 0 }
    }

    private var totalAmount: Decimal {
        eventsWithAmount.compactMap(\.amount).reduce(0, +)
    }

    private var averageAmount: Decimal? {
        guard !eventsWithAmount.isEmpty else { return nil }
        return totalAmount / Decimal(eventsWithAmount.count)
    }

    private var hasAmounts: Bool { totalAmount > 0 }

    private var predictedDate: Date? {
        guard scheduledEvents.isEmpty, let avg = averageIntervalMonths, completedCount >= 2 else {
            return nil
        }
        let sorted = completedEvents.sorted { $0.scheduledDate < $1.scheduledDate }
        guard let last = sorted.last else { return nil }
        let days = Int(avg * 30.44)
        return Calendar.current.date(byAdding: .day, value: days, to: last.scheduledDate)
    }

    private var suggestedNextDate: Date {
        if let predicted = predictedDate { return predicted }
        let sorted = completedEvents.sorted { $0.scheduledDate < $1.scheduledDate }
        if let last = sorted.last {
            return Calendar.current.date(byAdding: .year, value: 1, to: last.scheduledDate) ?? .now
        }
        return Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 16) {
                    heroCard
                    if hasAmounts && eventsWithAmount.count >= 2 {
                        amountChart
                    }
                    timeline
                    nextActionButton
                    deleteSeriesButton
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle("予定別の記録")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEventCreator) {
            if let source = latestCompletedEvent {
                NavigationStack {
                    EventCreatorView(copyingFrom: source, suggestedDate: suggestedNextDate)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { showEventCreator = false } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Palette.inkSoft)
                                }
                            }
                        }
                }
                .interactiveDismissDisabled()
            }
        }
        .alert("この履歴を削除しますか？", isPresented: $showSeriesDeleteAlert) {
            Button("完全に削除", role: .destructive) { performSeriesDelete() }
            Button("キャンセル", role: .cancel) {}
        } message: {
            if hasActiveUpcoming {
                Text("「\(seriesName)」のすべての履歴（\(completedCount)件）を削除します。完全に削除されて復元できません（これからの予定は残ります）。")
            } else {
                Text("「\(seriesName)」のすべての履歴（\(completedCount)件）を削除します。完全に削除されて復元できません。")
            }
        }
        // これからの予定が残っていても、見せる履歴が無くなったら一覧に戻る
        .onChange(of: completedCount) { _, newCount in
            if newCount == 0 { dismiss() }
        }
    }

    // MARK: - 1. Hero Card

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                Circle()
                    .fill(categoryColor(from: categoryHex))
                    .frame(width: 8, height: 8)
                Text(categoryName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.inkSoft)
                    .textCase(.uppercase)
            }

            Text(seriesName)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)

            statsGrid
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background {
            ZStack {
                Palette.surface
                Circle()
                    .fill(categoryColor(from: categoryHex).opacity(0.08))
                    .frame(width: 200, height: 200)
                    .offset(x: 100, y: -40)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    private var statsGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
            statCell(value: "\(completedCount)", label: "累計回数")

            if let avg = averageIntervalMonths {
                statCell(value: averageIntervalText(months: avg), label: "平均間隔")
            } else {
                statCell(value: "—", label: "平均間隔")
            }

            if hasAmounts {
                statCell(value: "¥\(totalAmount as NSDecimalNumber)", label: "累計金額")

                if let avg = averageAmount {
                    statCell(value: "¥\(avg as NSDecimalNumber)", label: "平均金額")
                } else {
                    statCell(value: "—", label: "平均金額")
                }
            }
        }
    }

    private func statCell(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Palette.inkFaint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Palette.ink.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 2. Prediction Card

    @ViewBuilder
    private var predictionCard: some View {
        if let scheduled = scheduledEvents.first {
            let days = scheduled.scheduledDate.daysFromNow
            nextScheduleCard(date: scheduled.scheduledDate.formattedYMD(), subtitle: "あと \(days) 日", title: "次回予定")
        } else if let predicted = predictedDate {
            nextScheduleCard(date: predicted.formattedYM() + " 頃", subtitle: "過去の平均間隔から算出", title: "次回予測")
        }
    }

    private func nextScheduleCard(date: String, subtitle: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.inkSoft)
                .textCase(.uppercase)

            Text(date)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)

            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.420, green: 0.373, blue: 0.722).opacity(0.10),
                    Color(red: 0.851, green: 0.478, blue: 0.608).opacity(0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(red: 0.420, green: 0.373, blue: 0.722).opacity(0.15), lineWidth: 1)
        )
    }

    // MARK: - 3. Amount Chart

    private var amountChart: some View {
        let data = eventsWithAmount
            .sorted { $0.scheduledDate < $1.scheduledDate }
            .map { ChartPoint(date: $0.scheduledDate, amount: NSDecimalNumber(decimal: $0.amount ?? 0).doubleValue) }

        return VStack(alignment: .leading, spacing: 8) {
            Text("金額推移")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)

            Chart(data) { point in
                LineMark(
                    x: .value("日付", point.date),
                    y: .value("金額", point.amount)
                )
                .foregroundStyle(Palette.premium)
                .interpolationMethod(.catmullRom)

                AreaMark(
                    x: .value("日付", point.date),
                    y: .value("金額", point.amount)
                )
                .foregroundStyle(
                    .linearGradient(
                        colors: [Palette.premium.opacity(0.3), Palette.premium.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                PointMark(
                    x: .value("日付", point.date),
                    y: .value("金額", point.amount)
                )
                .foregroundStyle(Palette.premium)
                .symbolSize(20)
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 2)) { value in
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(date.formattedYM())
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.inkFaint)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text("¥\(Int(v))")
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.inkFaint)
                        }
                    }
                }
            }
            .frame(height: 160)
        }
        .padding(16)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    // MARK: - 4. Timeline

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("タイムライン")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
                .padding(.bottom, 12)

            let sorted = completedEvents.sorted { ($0.completedAt ?? $0.scheduledDate) > ($1.completedAt ?? $1.scheduledDate) }

            ForEach(Array(sorted.enumerated()), id: \.element.id) { index, event in
                timelineRow(event: event, isLast: index == sorted.count - 1)
            }
        }
        .padding(16)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    private func timelineRow(event: Event, isLast: Bool) -> some View {
        let accentColor = categoryColor(from: event.category?.hexColor ?? "#888888")
        let isScheduled = event.status == .scheduled

        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle()
                    .fill(isScheduled ? Palette.inkFaint : accentColor)
                    .frame(width: 10, height: 10)
                    .padding(.top, 4)

                if !isLast {
                    Rectangle()
                        .fill(Palette.line)
                        .frame(width: 1)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 10)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text((isScheduled ? event.scheduledDate : (event.completedAt ?? event.scheduledDate)).formattedYMD())
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.ink)

                    if isScheduled {
                        Text("予定")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Palette.inkFaint)
                            .clipShape(Capsule())
                    }

                    Spacer()

                    if let amount = event.amount, amount > 0 {
                        Text("¥\(amount as NSDecimalNumber)")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(Palette.ink)
                    }
                }

                if !event.memo.isEmpty {
                    Text(event.memo)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkSoft)
                        .lineLimit(2)
                }

                if let fireDate = event.elapsedNotificationFireDate, fireDate > .now {
                    HStack(spacing: 4) {
                        Image(systemName: "bell.badge")
                            .font(.system(size: 9, weight: .medium))
                        Text("次回通知: \(fireDate.formattedYMD())")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(accentColor.opacity(0.10))
                    .clipShape(Capsule())
                }
            }
            .padding(.bottom, isLast ? 0 : 16)
        }
    }

    // MARK: - 5. Next Action Button

    @ViewBuilder
    private var nextActionButton: some View {
        if let recurring = recurringSeriesEvents.first {
            // 定期スケジュールが有効なら、新規作成の代わりに案内カードを表示
            activeRecurringInfoCard(nextDate: recurring.scheduledDate)
                .padding(.top, 8)
        } else if scheduledEvents.isEmpty {
            Button {
                showEventCreator = true
            } label: {
                Text("次回の予定を作成")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Palette.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(.top, 8)
        }
    }

    private func activeRecurringInfoCard(nextDate: Date) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 18))
                .foregroundStyle(Palette.inkSoft)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text("定期スケジュール有効")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.inkFaint)
                    .textCase(.uppercase)
                Text("次回: \(nextDate.formattedYMD())")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Text("自動的に次回予定が作成されます")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.inkSoft)
            }

            Spacer()
        }
        .padding(16)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - 6. Delete Series Button

    private var deleteSeriesButton: some View {
        Button {
            showSeriesDeleteAlert = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash")
                    .font(.system(size: 14))
                Text("この履歴を完全に削除")
                    .font(.system(size: 14, weight: .medium))
            }
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(.red.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }

    // MARK: - 7. Delete

    /// 完了済みの履歴だけを削除する。
    /// 同じシリーズの「これからの予定」（.scheduled / .recurring）まで消すと、
    /// 確認文に無い予定が消えて以後の通知も止まるため、対象に含めない。
    private func performSeriesDelete() {
        for event in completedEvents {
            modelContext.delete(event)
        }
        try? modelContext.save()
        Task { await NotificationPlanner.rebuild(context: modelContext) }
    }
}

// MARK: - ChartPoint

private struct ChartPoint: Identifiable {
    let id = UUID()
    let date: Date
    let amount: Double
}
