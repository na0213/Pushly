import SwiftUI
import SwiftData

enum CompletionChoice {
    case createNext
    case saveAsReminder(intervalMonths: Int?)
    case justFinish
}

struct CompletionSheet: View {
    let event: Event
    var onChoose: (CompletionChoice) -> Void

    @State private var showIntervalPicker = false
    @State private var selectedInterval = 3

    private let intervalOptions = [1, 2, 3, 6, 12]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("COMPLETE")
                .font(.eyebrow)
                .foregroundStyle(Palette.inkFaint)

            Text("この予定をどうしますか？")
                .font(.displayLg)
                .foregroundStyle(Palette.ink)

            VStack(spacing: 12) {
                CompletionOptionCard(
                    number: "01",
                    title: "次回の予定を作成する",
                    description: "同じ設定で、新しい予定日を設定します"
                ) {
                    onChoose(.createNext)
                }

                if showIntervalPicker {
                    reminderIntervalCard
                } else {
                    CompletionOptionCard(
                        number: "02",
                        title: "リマインドリストに保存",
                        description: "日程未定だけど、またやる予定として保存します"
                    ) {
                        showIntervalPicker = true
                    }
                }

                CompletionOptionCard(
                    number: "03",
                    title: "何もせず終了",
                    description: "履歴に保存して通知はしません"
                ) {
                    onChoose(.justFinish)
                }
            }

            Spacer()
        }
        .padding(20)
        .presentationDetents([.medium, .large])
    }

    private var reminderIntervalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Text("02")
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(red: 0.420, green: 0.373, blue: 0.722))
                    .frame(width: 36)

                Text("リマインド通知")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)

                Spacer()
            }

            Text("「前回から○ヶ月が経ちました」と通知します")
                .font(.caption)
                .foregroundStyle(Palette.inkSoft)

            HStack(spacing: 8) {
                ForEach(intervalOptions, id: \.self) { months in
                    Button {
                        selectedInterval = months
                    } label: {
                        Text("\(months)ヶ月")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(selectedInterval == months ? .white : Palette.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(selectedInterval == months ? Palette.ink : Palette.ink.opacity(0.06))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 12) {
                Button {
                    onChoose(.saveAsReminder(intervalMonths: selectedInterval))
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

                Button {
                    onChoose(.saveAsReminder(intervalMonths: nil))
                } label: {
                    Text("通知なしで保存")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.inkSoft)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Palette.ink.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .cardStyle()
    }
}

// MARK: - CompletionOptionCard

private struct CompletionOptionCard: View {
    let number: String
    let title: String
    let description: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(number)
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(red: 0.420, green: 0.373, blue: 0.722))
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
        }
        .buttonStyle(.plain)
        .cardStyle()
    }
}
