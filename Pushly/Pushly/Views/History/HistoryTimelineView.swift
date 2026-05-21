import SwiftUI
import SwiftData

struct HistoryTimelineView: View {
    let selectedCategoryID: UUID?

    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "completed" },
        sort: \Event.completedAt,
        order: .reverse
    )
    private var completedEvents: [Event]

    @State private var showPremiumPrompt = false

    private var filteredEvents: [Event] {
        guard let selectedCategoryID else { return completedEvents }
        return completedEvents.filter { $0.category?.id == selectedCategoryID }
    }

    var body: some View {
        Group {
            if filteredEvents.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredEvents) { event in
                            if let template = event.template {
                                if PremiumStore.isUnlocked {
                                    NavigationLink {
                                        SeriesDetailView(template: template)
                                    } label: {
                                        HistoryItemView(event: event)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Button {
                                        showPremiumPrompt = true
                                    } label: {
                                        HistoryItemView(event: event)
                                    }
                                    .buttonStyle(.plain)
                                }
                            } else {
                                HistoryItemView(event: event)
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

struct HistoryItemView: View {
    let event: Event

    private var accentColor: Color {
        categoryColor(from: event.category?.hexColor ?? "#8d8d95")
    }

    private var displayDate: String {
        (event.completedAt ?? event.scheduledDate).formattedYMD()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(accentColor)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(event.category?.name ?? "未分類")
                        .font(.eyebrow)
                        .foregroundStyle(Palette.inkSoft)

                    if let followUpMonths = event.followUpMonths {
                        Text("\(followUpMonths)ヶ月後")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(accentColor.opacity(0.16))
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
            }

            Spacer()

            if event.template != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.inkFaint)
            }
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
