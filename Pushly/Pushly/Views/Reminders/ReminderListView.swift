import SwiftUI
import SwiftData

struct ReminderListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "reminder" },
        sort: \Event.name
    )
    private var reminders: [Event]

    @State private var showCategoryManager = false
    @State private var reminderToDelete: Event?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                if reminders.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(reminders) { reminder in
                                NavigationLink {
                                    EventCreatorView(reminder: reminder)
                                } label: {
                                    ReminderCardView(reminder: reminder)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        reminderToDelete = reminder
                                    } label: {
                                        Label("削除", systemImage: "trash")
                                    }
                                }
                            }

                            Text("予定を作成すると次回通知は解除されます")
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.inkFaint)
                                .padding(.top, 4)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 100)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("このリマインドを削除しますか？", isPresented: deleteAlertBinding) {
                Button("削除", role: .destructive) {
                    if let reminder = reminderToDelete {
                        NotificationScheduler.shared.cancelNotifications(for: reminder)
                        modelContext.delete(reminder)
                        try? modelContext.save()
                    }
                    reminderToDelete = nil
                }
                Button("キャンセル", role: .cancel) {
                    reminderToDelete = nil
                }
            }
            .sheet(isPresented: $showCategoryManager) {
                CategoryManagerView()
            }
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { reminderToDelete != nil },
            set: { if !$0 { reminderToDelete = nil } }
        )
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("リマインドはありません")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.ink)
            Text("予定を完了するとき「リマインドリストに保存」を\n選ぶとここに表示されます")
                .font(.system(size: 14))
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
            Spacer()
        }
    }
}

// MARK: - ReminderCardView

struct ReminderCardView: View {
    let reminder: Event

    private var accentColor: Color {
        categoryColor(from: reminder.category?.hexColor ?? "#888888")
    }

    private var ruleCount: Int {
        (reminder.notificationRules ?? []).filter(\.isEnabled).count
    }

    private var nextNotificationDate: Date? {
        guard let interval = reminder.reminderIntervalMonths, interval > 0,
              let lastCompleted = reminder.lastCompletedDate else { return nil }
        guard let date = Calendar.current.date(byAdding: .month, value: interval, to: lastCompleted) else { return nil }
        return Calendar.current.date(
            bySettingHour: reminder.notifyHour,
            minute: reminder.notifyMinute,
            second: 0,
            of: date
        )
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(accentColor)
                .frame(width: 3, height: nextNotificationDate != nil ? 44 : 36)

            VStack(alignment: .leading, spacing: 3) {
                Text(reminder.category?.name ?? "未分類")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.inkFaint)
                    .textCase(.uppercase)

                Text(reminder.name)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)

                if let nextDate = nextNotificationDate {
                    Text("次回通知: \(nextDate.formattedYMDHm())")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.inkSoft)
                }
            }

            Spacer()

            if let interval = reminder.reminderIntervalMonths, interval > 0 {
                Text("\(interval)ヶ月後")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accentColor.opacity(0.16))
                    .clipShape(Capsule())
            } else if ruleCount > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 10))
                    Text("\(ruleCount)")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(Palette.inkFaint)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }
}
