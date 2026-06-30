//
//  PushlyWidget.swift
//  PushlyWidget
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Timeline Entry

struct PushlyEntry: TimelineEntry {
    let date: Date
    let nextEvent: WidgetEventSnapshot?
    var themeRawValue: String = "standard"
    var backgroundStyle: WidgetBackgroundStyle = .themeFollow
}

// MARK: - Provider

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PushlyEntry {
        PushlyEntry(date: .now, nextEvent: nil)
    }

    func snapshot(for configuration: PushlyWidgetConfigIntent, in context: Context) async -> PushlyEntry {
        currentEntry(style: configuration.backgroundStyle)
    }

    func timeline(for configuration: PushlyWidgetConfigIntent, in context: Context) async -> Timeline<PushlyEntry> {
        let entry = currentEntry(style: configuration.backgroundStyle)
        // 翌日0時に再ロード（残日数の更新）
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
        return Timeline(entries: [entry], policy: .after(tomorrow))
    }

    private func currentEntry(style: WidgetBackgroundStyle) -> PushlyEntry {
        let snapshot = loadSnapshot()
        let today = Calendar.current.startOfDay(for: .now)
        let upcoming = snapshot.events
            .filter { Calendar.current.startOfDay(for: $0.scheduledDate) >= today }
            .sorted { $0.scheduledDate < $1.scheduledDate }
        return PushlyEntry(
            date: .now,
            nextEvent: upcoming.first,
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

// MARK: - Widget Colors

private enum WidgetColors {
    // 文字色はテーマ非依存（アプリの Palette.ink / inkSoft と同値）
    static let ink     = Color(red: 0.122, green: 0.122, blue: 0.141)
    static let inkSoft = Color(red: 0.420, green: 0.420, blue: 0.470)
}

// MARK: - View

struct PushlyWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: PushlyEntry

    private var daysLeft: Int {
        guard let event = entry.nextEvent else { return 0 }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let target = cal.startOfDay(for: event.scheduledDate)
        return cal.dateComponents([.day], from: today, to: target).day ?? 0
    }

    private var countdownLabel: String {
        if daysLeft > 0 { "あと" }
        else if daysLeft == 0 { "今日" }
        else { "経過" }
    }

    var body: some View {
        if family == .accessoryRectangular {
            rectangularView
        } else {
            smallView
        }
    }

    @ViewBuilder
    private var rectangularView: some View {
        if let event = entry.nextEvent {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 10))
                    Text(event.categoryName)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(.secondary)

                Text(event.name)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(event.scheduledDateShort)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    if daysLeft == 0 {
                        Text("今日")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    } else if daysLeft > 0 {
                        Text("あと\(daysLeft)日")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 6) {
                Image(systemName: "bell.slash")
                Text("予定なし")
                    .font(.system(size: 13))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var smallView: some View {
        if let event = entry.nextEvent {
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color(hex: event.categoryHexColor) ?? .gray)
                    .frame(width: 4)
                    .padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(event.categoryName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(WidgetColors.inkSoft)
                        .lineLimit(1)

                    Text(event.name)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetColors.ink)
                        .lineLimit(2)

                    Spacer(minLength: 2)

                    Text(event.scheduledDateLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(WidgetColors.inkSoft)
                        .lineLimit(1)

                    HStack(alignment: .lastTextBaseline, spacing: 2) {
                        Text(countdownLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(WidgetColors.inkSoft)
                        Text("\(abs(daysLeft))")
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .foregroundStyle(WidgetColors.ink)
                        if daysLeft != 0 {
                            Text("日")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(WidgetColors.inkSoft)
                        }
                    }
                }
                .padding(.leading, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "bell.slash")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(WidgetColors.inkSoft.opacity(0.6))
                Text("予定なし")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(WidgetColors.inkSoft)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Widget

struct PushlyWidget: Widget {
    let kind: String = WidgetSharedConstants.widgetKind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: PushlyWidgetConfigIntent.self,
            provider: Provider()
        ) { entry in
            PushlyWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    widgetBackground(for: entry)
                }
        }
        .configurationDisplayName("次の予定")
        .description("直近の予定と残日数を表示します。")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }

    @ViewBuilder
    private func widgetBackground(for entry: PushlyEntry) -> some View {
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

#Preview(as: .systemSmall) {
    PushlyWidget()
} timeline: {
    PushlyEntry(date: .now, nextEvent: WidgetEventSnapshot(
        id: UUID(),
        name: "免許更新",
        scheduledDate: Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now,
        categoryName: "予約",
        categoryHexColor: "#5fa0a8"
    ))
    PushlyEntry(date: .now, nextEvent: nil)
}
