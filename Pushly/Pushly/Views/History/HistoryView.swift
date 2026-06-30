import SwiftUI
import SwiftData

struct HistoryView: View {
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(filter: #Predicate<Event> { $0.statusRaw == "completed" })
    private var completedEvents: [Event]

    @State private var currentMode: HistoryMode = .timeline
    @State private var selectedCategoryID: UUID?
    @State private var searchText = ""
    @State private var showSearch = false

    /// タイムライン・予定別ともに同じ抽出条件なので、空判定は親でまとめて行う。
    private var isEmpty: Bool {
        let query = searchText.lowercased()
        return !completedEvents.contains { event in
            if let selectedCategoryID, event.category?.id != selectedCategoryID {
                return false
            }
            if !query.isEmpty {
                let matchesName = event.name.lowercased().contains(query)
                let matchesCategory = event.category?.name.lowercased().contains(query) ?? false
                if !matchesName && !matchesCategory { return false }
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                VStack(spacing: 0) {
                    HStack {
                        modeSwitcher

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showSearch.toggle()
                                if !showSearch { searchText = "" }
                            }
                        } label: {
                            Image(systemName: showSearch ? "xmark" : "magnifyingglass")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.inkSoft)
                                .frame(width: 36, height: 36)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 14)

                    if showSearch {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 14))
                                .foregroundStyle(Palette.inkFaint)
                            TextField("予定名・カテゴリで検索", text: $searchText)
                                .font(.system(size: 14))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Palette.line, lineWidth: 1)
                        )
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                    }

                    categoryFilter
                        .padding(.top, 14)
                        .padding(.bottom, 12)

                    if isEmpty {
                        Spacer()
                    } else {
                        Group {
                            switch currentMode {
                            case .timeline:
                                HistoryTimelineView(selectedCategoryID: selectedCategoryID, searchText: searchText)
                            case .series:
                                HistoryGroupedView(selectedCategoryID: selectedCategoryID, searchText: searchText)
                            }
                        }
                    }
                }

                if isEmpty {
                    EmptyStateView(
                        title: "履歴はまだありません",
                        message: "完了した予定がここに表示されます"
                    )
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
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
            HStack(spacing: 20) {
                filterChip(label: "すべて", accentColor: Palette.ink, isActive: selectedCategoryID == nil) {
                    selectedCategoryID = nil
                }

                ForEach(categories.filter { !$0.isHidden }) { category in
                    filterChip(
                        label: category.name,
                        accentColor: categoryColor(from: category.hexColor),
                        isActive: selectedCategoryID == category.id
                    ) {
                        selectedCategoryID = category.id
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func filterChip(label: String, accentColor: Color, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 14, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? Palette.ink : Palette.inkSoft)

                Rectangle()
                    .fill(isActive ? accentColor : Color.clear)
                    .frame(height: 2)
                    .clipShape(Capsule())
            }
            .padding(.top, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.18), value: isActive)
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
