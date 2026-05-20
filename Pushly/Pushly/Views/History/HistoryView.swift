import SwiftUI
import SwiftData

struct HistoryView: View {
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var currentMode: HistoryMode = .timeline
    @State private var selectedCategoryID: UUID?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                VStack(spacing: 0) {
                    header
                    modeSwitcher
                        .padding(.horizontal, 20)
                        .padding(.top, 12)

                    categoryFilter
                        .padding(.top, 14)
                        .padding(.bottom, 12)

                    Group {
                        switch currentMode {
                        case .timeline:
                            HistoryTimelineView(selectedCategoryID: selectedCategoryID)
                        case .series:
                            HistoryGroupedView(selectedCategoryID: selectedCategoryID)
                        }
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        HStack {
            Text("履歴")
                .font(.displayLg)
                .foregroundStyle(Palette.ink)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    private var modeSwitcher: some View {
        HStack(spacing: 4) {
            modeButton(.timeline)
            modeButton(.series)
        }
        .padding(4)
        .background(Palette.surface.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Palette.line, lineWidth: 1)
        )
    }

    private func modeButton(_ mode: HistoryMode) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                currentMode = mode
            }
        } label: {
            Text(mode.title)
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(currentMode == mode ? .white : Palette.inkSoft)
                .background(currentMode == mode ? Palette.ink : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var categoryFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(label: "すべて", dotColor: nil, isActive: selectedCategoryID == nil) {
                    selectedCategoryID = nil
                }

                ForEach(categories.filter { !$0.isHidden }) { category in
                    filterChip(
                        label: category.name,
                        dotColor: categoryColor(from: category.hexColor),
                        isActive: selectedCategoryID == category.id
                    ) {
                        selectedCategoryID = category.id
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func filterChip(label: String, dotColor: Color?, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let dotColor {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 8, height: 8)
                }

                Text(label)
                    .font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(isActive ? .white : Palette.ink)
            .background(isActive ? Palette.ink : Palette.surface.opacity(0.8))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private enum HistoryMode: CaseIterable {
    case timeline
    case series

    var title: String {
        switch self {
        case .timeline: "タイムライン"
        case .series: "予定別"
        }
    }
}

