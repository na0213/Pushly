import SwiftUI
import SwiftData

struct HistoryTimelineView: View {
    @Environment(\.modelContext) private var modelContext
    let selectedCategoryID: UUID?
    var searchText: String = ""

    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "completed" },
        sort: \Event.completedAt,
        order: .reverse
    )
    private var completedEvents: [Event]

    @State private var eventToDelete: Event?

    private var filteredEvents: [Event] {
        var result = completedEvents
        if let selectedCategoryID {
            result = result.filter { $0.category?.id == selectedCategoryID }
        }
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter {
                $0.name.lowercased().contains(query)
                || ($0.category?.name.lowercased().contains(query) ?? false)
            }
        }
        return result
    }

    private struct MonthSection: Identifiable {
        let id: Date
        let title: String
        let events: [Event]
    }

    private static let monthHeaderFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "yyyy年M月"
        return f
    }()

    /// 完了月ごとにグループ化し、新しい月が先頭になるよう並べる。
    /// filteredEvents は completedAt の降順なので、各月内の並びもそのまま降順が保たれる。
    private var monthlySections: [MonthSection] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: filteredEvents) { event -> Date in
            let date = event.completedAt ?? event.scheduledDate
            let comps = calendar.dateComponents([.year, .month], from: date)
            return calendar.date(from: comps) ?? calendar.startOfDay(for: date)
        }
        return groups.keys.sorted(by: >).map { month in
            MonthSection(
                id: month,
                title: Self.monthHeaderFormatter.string(from: month),
                events: groups[month] ?? []
            )
        }
    }

    var body: some View {
        List {
            ForEach(monthlySections) { section in
                Section {
                    ForEach(section.events) { event in
                        NavigationLink {
                            EventDetailView(event: event)
                        } label: {
                            HistoryItemView(event: event)
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                eventToDelete = event
                            } label: {
                                Label("削除", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text(section.title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.inkSoft)
                        .textCase(nil)
                        .listRowInsets(EdgeInsets(top: 16, leading: 20, bottom: 4, trailing: 20))
                        .listRowBackground(Color.clear)
                }
            }
            Color.clear
                .frame(height: 80)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .alert("この履歴を削除しますか？", isPresented: deleteAlertBinding) {
            Button("削除", role: .destructive) {
                if let event = eventToDelete {
                    modelContext.delete(event)
                    try? modelContext.save()
                    Task { await NotificationPlanner.rebuild(context: modelContext) }
                }
                eventToDelete = nil
            }
            Button("キャンセル", role: .cancel) {
                eventToDelete = nil
            }
        } message: {
            Text("完全に削除されて復元できません。")
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { eventToDelete != nil },
            set: { if !$0 { eventToDelete = nil } }
        )
    }

}

struct HistoryItemView: View {
    let event: Event

    private var accentColor: Color {
        categoryColor(from: event.category?.hexColor ?? "#8d8d95")
    }

    private var displayDate: String {
        (event.completedAt ?? event.scheduledDate).formattedYMD()
    }

    /// 定期由来の完了予定か。
    /// - seriesID: 定期登録時／自動繰り越し時に必ず付与される「シリーズ所属印」。
    ///   完了と同時に定期登録した最初の予定（intervalMonths を持たない本体）もこれで拾える。
    /// - recurringIntervalMonths: 自動繰り越しされたサイクルの保険的フォールバック。
    private var isRecurringDerived: Bool {
        event.seriesID != nil || event.recurringIntervalMonths != nil
    }

    /// 経過通知の発火予定日 (未発火の場合のみ表示)
    private var elapsedNotificationText: String? {
        guard let fireDate = event.elapsedNotificationFireDate, fireDate > .now else {
            return nil
        }
        return "次回通知: \(fireDate.formattedYMD())"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(accentColor)
                .frame(width: 4, height: 52)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(event.category?.name ?? "未分類")
                        .font(.eyebrow)
                        .foregroundStyle(Palette.inkSoft)

                    if isRecurringDerived {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 8, weight: .bold))
                            Text("定期")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(Palette.inkSoft)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.05))
                        .clipShape(Capsule())
                    }
                }

                Text(event.name)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text(displayDate)
                    if let amountText {
                        Text(amountText)
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)

                if let elapsedNotificationText {
                    HStack(spacing: 4) {
                        Image(systemName: "bell.badge")
                            .font(.system(size: 9, weight: .medium))
                        Text(elapsedNotificationText)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(accentColor.opacity(0.10))
                    .clipShape(Capsule())
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Palette.surface.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Palette.line, lineWidth: 1)
        )
    }

    private var amountText: String? {
        guard let amount = event.amount else { return nil }
        return "¥\(amount as NSDecimalNumber)"
    }
}
