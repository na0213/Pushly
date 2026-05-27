import SwiftUI
import SwiftData

struct HistoryGroupedView: View {
    let selectedCategoryID: UUID?
    var searchText: String = ""

    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "completed" },
        sort: \Event.completedAt,
        order: .reverse
    )
    private var completedEvents: [Event]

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

            let key = "\(event.name)|\(event.category?.id.uuidString ?? "none")"
            if var group = dict[key] {
                group.events.append(event)
                if let completed = event.completedAt, completed > group.latestDate {
                    group.latestDate = completed
                }
                dict[key] = group
            } else {
                dict[key] = EventGroup(
                    name: event.name,
                    categoryName: event.category?.name,
                    categoryHex: event.category?.hexColor,
                    categoryID: event.category?.id,
                    events: [event],
                    latestDate: event.completedAt ?? event.scheduledDate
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
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(groups, id: \.key) { group in
                            if PremiumStore.shared.isUnlocked {
                                NavigationLink {
                                    SeriesDetailView(
                                        seriesName: group.name,
                                        categoryID: group.categoryID
                                    )
                                } label: {
                                    GroupedCardView(group: group)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    showPremiumPrompt = true
                                } label: {
                                    GroupedCardView(group: group)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 100)
                }
            }
        }
        .alert("プレミアム機能です", isPresented: $showPremiumPrompt) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("履歴の詳細表示にはプレミアムプランが必要です。")
        }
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
    let name: String
    let categoryName: String?
    let categoryHex: String?
    let categoryID: UUID?
    var events: [Event]
    var latestDate: Date

    var key: String {
        "\(name)|\(categoryID?.uuidString ?? "none")"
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
