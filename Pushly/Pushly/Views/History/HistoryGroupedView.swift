import SwiftUI
import SwiftData

struct HistoryGroupedView: View {
    @Environment(\.modelContext) private var modelContext
    let selectedCategoryID: UUID?
    var searchText: String = ""

    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "completed" },
        sort: \Event.completedAt,
        order: .reverse
    )
    private var completedEvents: [Event]

    @State private var groupToDelete: EventGroup?
    @State private var premiumStore = PremiumStore.shared

    private var groups: [EventGroup] {
        var dict: [String: EventGroup] = [:]
        let query = searchText.lowercased()

        for event in completedEvents {
            if let categoryID = selectedCategoryID, event.category?.id != categoryID {
                continue
            }

            if !searchText.isEmpty {
                let matchesName = event.name.lowercased().contains(query)
                let matchesCategory = event.category?.name.lowercased().contains(query) ?? false
                if !matchesName && !matchesCategory { continue }
            }

            // seriesID があればそれで同一性を判定（リネームしても分裂しない）。
            // 無い単発予定は従来どおり「名前＋カテゴリ」でグループ化。
            let key = event.seriesID?.uuidString ?? "\(event.name)|\(event.category?.id.uuidString ?? "none")"
            let eventDate = event.completedAt ?? event.scheduledDate
            if var group = dict[key] {
                group.events.append(event)
                if eventDate > group.latestDate {
                    group.latestDate = eventDate
                    // 表示名は最新サイクルの名前を採用（リネーム後は新名で表示）
                    group.name = event.name
                }
                dict[key] = group
            } else {
                dict[key] = EventGroup(
                    seriesID: event.seriesID,
                    name: event.name,
                    categoryName: event.category?.name,
                    categoryHex: event.category?.hexColor,
                    categoryID: event.category?.id,
                    events: [event],
                    latestDate: eventDate
                )
            }
        }

        return dict.values.sorted { $0.latestDate > $1.latestDate }
    }

    @State private var showPremiumPrompt = false

    var body: some View {
        Group {
            if groups.isEmpty {
                emptyState
            } else {
                List {
                    ForEach(groups, id: \.key) { group in
                        Group {
                            if premiumStore.isUnlocked {
                                NavigationLink {
                                    SeriesDetailView(
                                        seriesID: group.seriesID,
                                        seriesName: group.name,
                                        categoryID: group.categoryID
                                    )
                                } label: {
                                    GroupedCardView(group: group)
                                }
                            } else {
                                Button {
                                    showPremiumPrompt = true
                                } label: {
                                    GroupedCardView(group: group)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                groupToDelete = group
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
        .alert("プレミアム機能です", isPresented: $showPremiumPrompt) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("履歴の詳細表示にはプレミアムプランが必要です。")
        }
        .task {
            await premiumStore.checkEntitlement()
        }
        .alert("この履歴を削除しますか？", isPresented: deleteAlertBinding) {
            Button("完全に削除", role: .destructive) {
                if let group = groupToDelete {
                    performDelete(group: group)
                }
                groupToDelete = nil
            }
            Button("キャンセル", role: .cancel) {
                groupToDelete = nil
            }
        } message: {
            if let group = groupToDelete {
                Text("「\(group.name)」のすべての履歴（\(group.events.count)件）を削除します。完全に削除されて復元できません。")
            }
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { groupToDelete != nil },
            set: { if !$0 { groupToDelete = nil } }
        )
    }

    private func performDelete(group: EventGroup) {
        for event in group.events {
            modelContext.delete(event)
        }
        try? modelContext.save()
        Task { await NotificationPlanner.rebuild(context: modelContext) }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Text("履歴はまだありません")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.ink)
            Text("完了した予定がここに表示されます")
                .font(.system(size: 13))
                .foregroundStyle(Palette.inkSoft)
            Spacer()
        }
    }
}

// MARK: - EventGroup

struct EventGroup {
    let seriesID: UUID?
    var name: String
    let categoryName: String?
    let categoryHex: String?
    let categoryID: UUID?
    var events: [Event]
    var latestDate: Date

    var key: String {
        seriesID?.uuidString ?? "\(name)|\(categoryID?.uuidString ?? "none")"
    }
}

// MARK: - GroupedCardView

private struct GroupedCardView: View {
    let group: EventGroup

    private var accentColor: Color {
        categoryColor(from: group.categoryHex ?? "#888888")
    }

    private var totalAmount: Decimal {
        group.events.compactMap(\.amount).reduce(0, +)
    }

    private var lastDateText: String {
        group.latestDate.formattedYMD()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accentColor)
                    .frame(width: 3, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text(group.categoryName ?? "未分類")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.inkFaint)
                        .textCase(.uppercase)
                    Text(group.name)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkFaint)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            Rectangle()
                .fill(Palette.line)
                .frame(height: 1)
                .padding(.horizontal, 16)

            HStack(spacing: 0) {
                statItem(value: "\(group.events.count)", label: "回")

                statDivider

                statItem(value: lastDateText, label: "前回")

                if totalAmount > 0 {
                    statDivider
                    statItem(value: "¥\(totalAmount as NSDecimalNumber)", label: "累計")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    private func statItem(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(Palette.inkFaint)
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Palette.line)
            .frame(width: 1, height: 24)
    }
}
