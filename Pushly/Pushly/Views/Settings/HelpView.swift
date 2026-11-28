import SwiftUI

/// 設定 > サポート >「困ったときは」。項目をタップすると、その場で答えが開く。
struct HelpView: View {
    @State private var expandedTopics: Set<HelpTopic.ID> = []

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 16) {
                    ForEach(HelpContent.sections) { section in
                        sectionView(section)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle("困ったときは")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sectionView(_ section: HelpSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(section.title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(section.topics) { topic in
                    if topic != section.topics.first {
                        Divider().padding(.leading, 16)
                    }
                    topicView(topic)
                }
            }
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
        }
    }

    private func topicView(_ topic: HelpTopic) -> some View {
        let isExpanded = expandedTopics.contains(topic.id)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    toggle(topic)
                }
            } label: {
                HStack(spacing: 12) {
                    Text(topic.question)
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.inkFaint)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "開いています" : "閉じています")

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(topic.answer, id: \.self) { paragraph in
                        answerText(paragraph)
                    }
                    if !topic.steps.isEmpty {
                        stepList(topic.steps)
                    }
                    ForEach(topic.notes, id: \.self) { paragraph in
                        answerText(paragraph)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .transition(.opacity)
            }
        }
    }

    private func answerText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .lineSpacing(4)
            .foregroundStyle(Palette.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 番号つきの手順。2行目以降も本文の頭に揃うよう、番号と本文を分けて並べる。
    private func stepList(_ steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(index + 1).")
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    answerText(step)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.leading, 4)
    }

    private func toggle(_ topic: HelpTopic) {
        if expandedTopics.contains(topic.id) {
            expandedTopics.remove(topic.id)
        } else {
            expandedTopics.insert(topic.id)
        }
    }
}
