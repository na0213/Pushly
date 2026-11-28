import Foundation
import Testing
@testable import Pushly

/// 「困ったときは」の文章が、アプリの実際の動きと食い違わないようにする。
@MainActor
struct HelpContentTests {
    private var topics: [HelpTopic] { HelpContent.sections.flatMap(\.topics) }

    private func topic(_ question: String) -> HelpTopic? {
        topics.first { $0.question == question }
    }

    private func answer(to question: String) -> String {
        guard let topic = topic(question) else { return "" }
        return (topic.answer + topic.steps + topic.notes).joined()
    }

    @Test func 空の項目がない() {
        #expect(!HelpContent.sections.isEmpty)
        for section in HelpContent.sections {
            #expect(!section.title.isEmpty)
            #expect(!section.topics.isEmpty)
        }
        for topic in topics {
            #expect(!topic.question.isEmpty)
            #expect(!topic.answer.isEmpty)
            #expect((topic.answer + topic.steps + topic.notes).allSatisfy { !$0.isEmpty })
        }
    }

    @Test func 見出しと質問が重複していない() {
        #expect(Set(HelpContent.sections.map(\.id)).count == HelpContent.sections.count)
        #expect(Set(topics.map(\.id)).count == topics.count)
    }

    @Test func 機種変更は購入の復元をバックアップの復元より先に案内する() throws {
        let steps = try #require(topic("機種変更するときはどうすればいいですか？")).steps
        let purchase = try #require(steps.firstIndex { $0.contains("「購入を復元する」") })
        let backup = try #require(steps.firstIndex { $0.contains("「バックアップから復元」") })
        #expect(purchase < backup)
    }

    @Test func 通知のタイミングの名前が画面と一致する() {
        let text = answer(to: "どんなタイミングで通知を設定できますか？")
        for timing in NotificationTiming.allCases {
            #expect(text.contains(timing.label))
        }
    }

    @Test func リングに色がつく日数が実装と一致する() throws {
        func progress(daysAhead: Int) throws -> Double {
            let date = try #require(Calendar.current.date(byAdding: .day, value: daysAhead, to: .now))
            return cycleProgress(for: Event(name: "テスト予定", category: nil, scheduledDate: date))
        }
        let text = answer(to: "一覧の丸いリングは何を表していますか？")
        #expect(text.contains("30日を切ると色がつきはじめ"))
        #expect(text.contains("30日以上先の予定では、まだ色はつきません"))
        #expect(try progress(daysAhead: 29) > 0)
        #expect(try progress(daysAhead: 30) == 0)
    }
}
