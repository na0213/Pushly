import SwiftUI
import SwiftData

enum CompletionChoice {
    case createNext
    case elapsedNotification(intervalMonths: Int)
    case registerAsRecurring(intervalMonths: Int, anchorDay: Int)
    case justFinish
}

struct CompletionSheet: View {
    let event: Event
    var onChoose: (CompletionChoice) -> Void

    @State private var expanded: Section = .none
    @State private var elapsedMonths = 3
    @State private var recurringMonths = 1
    @State private var recurringAnchorDay: Int

    private let monthsRange = Array(1...12)
    private let daysRange = Array(1...31)
    private let accentColor = Color(red: 0.420, green: 0.373, blue: 0.722)

    enum Section { case none, elapsed, recurring }

    init(event: Event, onChoose: @escaping (CompletionChoice) -> Void) {
        self.event = event
        self.onChoose = onChoose
        // 発生日のデフォルトは今日の日
        let day = Calendar.current.component(.day, from: .now)
        _recurringAnchorDay = State(initialValue: day)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("COMPLETE")
                    .font(.eyebrow)
                    .foregroundStyle(Palette.inkFaint)

                Text("この予定をどうしますか？")
                    .font(.displayLg)
                    .foregroundStyle(Palette.ink)

                VStack(spacing: 12) {
                    // 01 次回の予定を作成する
                    CompletionOptionCard(
                        number: "01",
                        title: "次回の予定を作成する",
                        description: "同じ設定で、新しい予定日を設定します",
                        accentColor: accentColor
                    ) {
                        onChoose(.createNext)
                    }

                    // 02 経過通知
                    if expanded == .elapsed {
                        elapsedNotificationCard
                    } else {
                        CompletionOptionCard(
                            number: "02",
                            title: "経過通知",
                            description: "「前回から〇ヶ月経ちました」と通知します。次回予定は作成せず、履歴に残ります",
                            accentColor: accentColor
                        ) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                expanded = .elapsed
                            }
                        }
                    }

                    // 03 定期予定として登録
                    if expanded == .recurring {
                        recurringCard
                    } else {
                        CompletionOptionCard(
                            number: "03",
                            title: "定期予定として登録",
                            description: "〇ヶ月ごと自動で次回予定を作成します",
                            accentColor: accentColor
                        ) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                expanded = .recurring
                            }
                        }
                    }

                    // 04 何もせず終了
                    CompletionOptionCard(
                        number: "04",
                        title: "何もせず終了",
                        description: "履歴に保存して通知はしません",
                        accentColor: accentColor
                    ) {
                        onChoose(.justFinish)
                    }
                }
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - 02 経過通知カード

    private var elapsedNotificationDateText: String {
        let date = Calendar.current.date(byAdding: .month, value: elapsedMonths, to: .now) ?? .now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }

    private var elapsedNotificationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Text("02")
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(accentColor)
                    .frame(width: 36)

                Text("経過通知")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)

                Spacer()
            }

            Text("「前回から〇ヶ月経ちました」と通知します。次回予定は作成せず、履歴に残ります")
                .font(.caption)
                .foregroundStyle(Palette.inkSoft)

            HStack(spacing: 8) {
                monthPicker(selection: $elapsedMonths)
                Text("ヶ月後")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text("\(elapsedNotificationDateText)に通知")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
            }

            Button {
                onChoose(.elapsedNotification(intervalMonths: elapsedMonths))
            } label: {
                Text("通知ありで保存")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Palette.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .cardStyle()
    }

    // MARK: - 03 定期予定カード

    private var nextRecurringDateText: String {
        let date = computedNextRecurringDate()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }

    private var recurringCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Text("03")
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(accentColor)
                    .frame(width: 36)

                Text("定期予定として登録")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)

                Spacer()
            }

            Text("指定した周期で自動的に次回予定を作成します")
                .font(.caption)
                .foregroundStyle(Palette.inkSoft)

            HStack(spacing: 8) {
                monthPicker(selection: $recurringMonths)
                Text("ヶ月ごと")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink)

                dayPicker(selection: $recurringAnchorDay)
                Text("日")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink)

                Spacer()
            }

            Text("次回: \(nextRecurringDateText)")
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)

            Button {
                onChoose(.registerAsRecurring(
                    intervalMonths: recurringMonths,
                    anchorDay: recurringAnchorDay
                ))
            } label: {
                Text("定期予定として登録")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Palette.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .cardStyle()
    }

    private func computedNextRecurringDate() -> Date {
        let cal = Calendar.current
        guard let advanced = cal.date(byAdding: .month, value: recurringMonths, to: .now) else { return .now }
        var comps = cal.dateComponents([.year, .month], from: advanced)
        // 月末を超える日は月末日にフォールバック
        let maxDay = cal.range(of: .day, in: .month, for: advanced)?.count ?? 31
        comps.day = min(recurringAnchorDay, maxDay)
        return cal.date(from: comps) ?? advanced
    }

    // MARK: - Helpers

    @ViewBuilder
    private func monthPicker(selection: Binding<Int>) -> some View {
        Menu {
            Picker("", selection: selection) {
                ForEach(monthsRange, id: \.self) { months in
                    Text("\(months)").tag(months)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("\(selection.wrappedValue)")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Palette.ink.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    @ViewBuilder
    private func dayPicker(selection: Binding<Int>) -> some View {
        Menu {
            Picker("", selection: selection) {
                ForEach(daysRange, id: \.self) { day in
                    Text("\(day)").tag(day)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("\(selection.wrappedValue)")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Palette.ink.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

// MARK: - CompletionOptionCard

private struct CompletionOptionCard: View {
    let number: String
    let title: String
    let description: String
    let accentColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(number)
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(accentColor)
                    .frame(width: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Palette.inkFaint)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .cardStyle()
    }
}
