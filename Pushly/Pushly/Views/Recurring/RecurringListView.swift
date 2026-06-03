import SwiftUI
import SwiftData

/// 定期予定 (status == .recurring) の一覧画面。
/// 周期・発生日の編集は EventDetailView (既存) を流用。
struct RecurringListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "recurring" },
        sort: \Event.scheduledDate
    )
    private var recurringEvents: [Event]

    @State private var eventToDelete: Event?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                if recurringEvents.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("この定期予定を削除しますか？", isPresented: deleteAlertBinding) {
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
                Text("通知も取り消され、今後の自動作成も停止します。完全に削除されて復元できません（すでに完了した履歴は残ります）。")
            }
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { eventToDelete != nil },
            set: { if !$0 { eventToDelete = nil } }
        )
    }

    // MARK: - Empty

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("定期予定はありません")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.ink)
            Text("予定の完了時に「定期予定として登録」を選ぶと、\n指定した周期で自動的に次回予定が作成されます。")
                .font(.system(size: 14))
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(.horizontal, 20)
    }

    // MARK: - List

    private var list: some View {
        List {
            VStack(alignment: .leading, spacing: 6) {
                Text("毎月のサブスクなど、自動で繰り返す予定の一覧です")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Text("次回発生日になると自動で完了して、新しい予定が作成されます")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkFaint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 8, trailing: 20))

            ForEach(recurringEvents) { event in
                NavigationLink {
                    EventCreatorView(editingRecurring: event)
                } label: {
                    RecurringCardView(event: event)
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

            Color.clear
                .frame(height: 80)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

// MARK: - RecurringCardView

struct RecurringCardView: View {
    let event: Event

    private var accentColor: Color {
        categoryColor(from: event.category?.hexColor ?? "#888888")
    }

    private var cycleText: String {
        guard let months = event.recurringIntervalMonths,
              let day = event.recurringAnchorDay else { return "—" }
        return "\(months)ヶ月ごと · \(day)日"
    }

    private var nextDateText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "次回 yyyy.MM.dd"
        return formatter.string(from: event.scheduledDate)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(accentColor)
                .frame(width: 3, height: 44)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(event.name)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                    RecurringBadge()
                }

                Text(cycleText)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)

                Text(nextDateText)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.inkFaint)
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }
}
