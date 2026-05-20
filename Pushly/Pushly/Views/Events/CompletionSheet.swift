import SwiftUI
import SwiftData

enum CompletionChoice {
    case createNext
    case followUp(months: Int)
    case justFinish
}

struct CompletionSheet: View {
    @Environment(\.modelContext) private var modelContext

    let event: Event
    var onComplete: (CompletionChoice) -> Void

    @State private var followUpMonths = 12

    private var isOneShot: Bool {
        event.template?.isOneShot ?? true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("COMPLETE")
                .font(.eyebrow)
                .foregroundStyle(Palette.inkFaint)

            Text("この予定をどうしますか？")
                .font(.displayLg)
                .foregroundStyle(Palette.ink)

            VStack(spacing: 12) {
                if !isOneShot {
                    CompletionOptionCard(
                        number: "01",
                        title: "次回の予定を作成する",
                        description: "同じテンプレートで、新しい予定日を設定します"
                    ) {
                        NotificationScheduler.shared.cancelNotifications(for: event)
                        completeEvent()
                        onComplete(.createNext)
                    }
                }

                CompletionOptionCard(
                    number: isOneShot ? "01" : "02",
                    title: "あとでリマインドする",
                    description: "「前回から〇ヶ月たちました」と通知します"
                ) {
                    NotificationScheduler.shared.cancelNotifications(for: event)
                    event.followUpMonths = followUpMonths
                    completeEvent()
                    Task {
                        await NotificationScheduler.shared.scheduleFollowUp(for: event, months: followUpMonths)
                    }
                    onComplete(.followUp(months: followUpMonths))
                }

                HStack {
                    Text("\(followUpMonths) ヶ月後")
                        .font(.subheadline)
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Stepper("", value: $followUpMonths, in: 1...36)
                        .labelsHidden()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)

                CompletionOptionCard(
                    number: isOneShot ? "02" : "03",
                    title: "何もせず終了",
                    description: "履歴に保存して通知はしません"
                ) {
                    NotificationScheduler.shared.cancelNotifications(for: event)
                    completeEvent()
                    onComplete(.justFinish)
                }
            }

            Spacer()
        }
        .padding(20)
        .presentationDetents([.medium, .large])
    }

    private func completeEvent() {
        event.status = .completed
        event.completedAt = .now
        try? modelContext.save()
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
