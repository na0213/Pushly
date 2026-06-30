//
//  PushlyListWidget.swift
//  PushlyWidget
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Timeline Entry

struct PushlyListEntry: TimelineEntry {
    let date: Date
    let events: [WidgetEventSnapshot]
    var themeRawValue: String = "standard"
    var backgroundStyle: WidgetBackgroundStyle = .themeFollow
}

// MARK: - Provider

struct ListProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PushlyListEntry {
        PushlyListEntry(date: .now, events: [])
    }

    func snapshot(for configuration: PushlyWidgetConfigIntent, in context: Context) async -> PushlyListEntry {
        currentEntry(style: configuration.backgroundStyle)
    }

    func timeline(for configuration: PushlyWidgetConfigIntent, in context: Context) async -> Timeline<PushlyListEntry> {
        let entry = currentEntry(style: configuration.backgroundStyle)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
        return Timeline(entries: [entry], policy: .after(tomorrow))
    }

    private func currentEntry(style: WidgetBackgroundStyle) -> PushlyListEntry {
        let snapshot = loadSnapshot()
        let today = Calendar.current.startOfDay(for: .now)
        let upcoming = snapshot.events
            .filter { Calendar.current.startOfDay(for: $0.scheduledDate) >= today }
            .sorted { $0.scheduledDate < $1.scheduledDate }
        return PushlyListEntry(
            date: .now,
            events: Array(upcoming.prefix(3)),
            themeRawValue: WidgetSharedConstants.currentThemeRawValue,
            backgroundStyle: style
        )
    }

    private func loadSnapshot() -> WidgetSnapshot {
        guard let url = WidgetSharedConstants.snapshotURL,
              let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return .empty
        }
        return snapshot
    }
}

// MARK: - Widget Colors (List)

private enum ListWidgetColors {
    // 文字色はテーマ非依存（アプリの Palette.ink / inkSoft と同値）
    static let ink     = Color(red: 0.122, green: 0.122, blue: 0.141)
    static let inkSoft = Color(red: 0.420, green: 0.420, blue: 0.470)
}

// MARK: - View

struct PushlyListWidgetEntryView: View {
    var entry: PushlyListEntry

    var body: some View {
        if entry.events.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "bell.slash")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(ListWidgetColors.inkSoft.opacity(0.6))
                Text("予定はありません")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(ListWidgetColors.inkSoft)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("次の予定")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(ListWidgetColors.inkSoft)
                    .textCase(.uppercase)

                VStack(spacing: 8) {
                    ForEach(entry.events, id: \.id) { event in
                        eventRow(event)
                    }
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func eventRow(_ event: WidgetEventSnapshot) -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let target = cal.startOfDay(for: event.scheduledDate)
        let days = cal.dateComponents([.day], from: today, to: target).day ?? 0

        return HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(Color(hex: event.categoryHexColor) ?? .gray)
                .frame(width: 3, height: 32)

            VStack(alignment: .leading, spacing: 1) {
                Text(event.categoryName)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(ListWidgetColors.inkSoft)
                    .lineLimit(1)
                Text(event.name)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(ListWidgetColors.ink)
                    .lineLimit(1)
                Text(event.scheduledDateLabel)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(ListWidgetColors.inkSoft)
                    .lineLimit(1)
            }
            .padding(.leading, 8)

            Spacer(minLength: 4)

            countdownBadge(days: days)
        }
    }

    private func countdownBadge(days: Int) -> some View {
        Group {
            if days == 0 {
                Text("今日")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(Color(red: 0.851, green: 0.604, blue: 0.478))
                    )
            } else if days > 0 {
                HStack(spacing: 1) {
                    Text("\(days)")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(ListWidgetColors.ink)
                    Text("日")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(ListWidgetColors.inkSoft)
                }
            }
        }
    }
}

// MARK: - Widget

struct PushlyListWidget: Widget {
    let kind: String = "PushlyListWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: PushlyWidgetConfigIntent.self,
            provider: ListProvider()
        ) { entry in
            PushlyListWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    widgetBackground(for: entry)
                }
        }
        .configurationDisplayName("予定リスト")
        .description("直近の予定を最大3件リスト表示します。")
        .supportedFamilies([.systemMedium])
    }

    @ViewBuilder
    private func widgetBackground(for entry: PushlyListEntry) -> some View {
        switch entry.backgroundStyle {
        case .white:
            Color.white
        case .themeFollow:
            let c = WidgetThemePalette.colors(for: entry.themeRawValue)
            LinearGradient(
                colors: [c.start, c.mid, c.end],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

// MARK: - Color from hex

private extension Color {
    init?(hex: String) {
        var hexString = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if hexString.hasPrefix("#") { hexString.removeFirst() }
        guard hexString.count == 6, let rgb = UInt32(hexString, radix: 16) else { return nil }
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Preview

#Preview(as: .systemMedium) {
    PushlyListWidget()
} timeline: {
    PushlyListEntry(date: .now, events: [
        WidgetEventSnapshot(
            id: UUID(),
            name: "免許更新",
            scheduledDate: Calendar.current.date(byAdding: .day, value: 0, to: .now) ?? .now,
            categoryName: "予約",
            categoryHexColor: "#5fa0a8"
        ),
        WidgetEventSnapshot(
            id: UUID(),
            name: "Netflixサブスク更新",
            scheduledDate: Calendar.current.date(byAdding: .day, value: 5, to: .now) ?? .now,
            categoryName: "サブスク",
            categoryHexColor: "#8d7bc4"
        ),
        WidgetEventSnapshot(
            id: UUID(),
            name: "健康診断",
            scheduledDate: Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now,
            categoryName: "健康",
            categoryHexColor: "#8aa66a"
        ),
    ])
}
