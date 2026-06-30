import SwiftUI
import SwiftData

enum CompletionChoice {
    case createNext
    case elapsedNotification(intervalMonths: Int)
    case justFinish
}

/// 期間の単位。経過通知・定期予定の周期入力で「ヶ月／年」を切り替える。
/// データモデル側は一貫して「月数」で保持し、UI 表示のときだけこの単位で見せる。
enum CycleUnit: String, CaseIterable, Identifiable {
    case month
    case year

    var id: String { rawValue }
    var label: String { self == .month ? "ヶ月" : "年" }

    /// この単位の表示値を月数に換算する（年 → ×12）。
    func months(for value: Int) -> Int {
        self == .year ? value * 12 : value
    }

    /// 月数を「表示値 + 単位」に分解する。12 の倍数なら年単位に寄せる。
    static func decompose(months: Int) -> (value: Int, unit: CycleUnit) {
        if months >= 12 && months % 12 == 0 {
            return (months / 12, .year)
        }
        return (months, .month)
    }

    /// 月数を「3年」「5ヶ月」のような表示文字列にする。
    static func intervalLabel(months: Int) -> String {
        let (value, unit) = decompose(months: months)
        return "\(value)\(unit.label)"
    }
}

struct CompletionSheet: View {
    let event: Event
    var onChoose: (CompletionChoice) -> Void

    @State private var expanded: Section = .none
    @State private var elapsedMonths = 3
    @State private var elapsedUnit: CycleUnit = .month

    private let monthsRange = Array(1...12)
    private let accentColor = Color(red: 0.420, green: 0.373, blue: 0.722)

    enum Section { case none, elapsed }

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

                    // 03 何もせず終了
                    CompletionOptionCard(
                        number: "03",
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
        let baseDate = min(event.scheduledDate, .now)
        let months = elapsedUnit.months(for: elapsedMonths)
        let date = Calendar.current.date(byAdding: .month, value: months, to: baseDate) ?? baseDate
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
                unitPicker(selection: $elapsedUnit)
                Text("後")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text("\(elapsedNotificationDateText)に通知")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
            }

            Button {
                onChoose(.elapsedNotification(intervalMonths: elapsedUnit.months(for: elapsedMonths)))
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
    private func unitPicker(selection: Binding<CycleUnit>) -> some View {
        Menu {
            Picker("", selection: selection) {
                ForEach(CycleUnit.allCases) { unit in
                    Text(unit.label).tag(unit)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(selection.wrappedValue.label)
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
