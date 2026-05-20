import SwiftUI
import SwiftData

struct SeriesDetailView: View {
    let template: Template

    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "completed" },
        sort: \Event.completedAt,
        order: .reverse
    )
    private var completedEvents: [Event]

    private var seriesEvents: [Event] {
        completedEvents.filter { $0.template?.id == template.id }
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(template.category?.name ?? "未分類")
                            .font(.eyebrow)
                            .foregroundStyle(Palette.inkSoft)

                        Text(template.name)
                            .font(.displayLg)
                            .foregroundStyle(Palette.ink)

                        Text("完了 \(seriesEvents.count)件")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.inkSoft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                    LazyVStack(spacing: 10) {
                        ForEach(seriesEvents) { event in
                            HistoryItemView(event: event)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
            }
        }
        .navigationTitle("履歴詳細")
        .navigationBarTitleDisplayMode(.inline)
    }
}
