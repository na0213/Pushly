import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "scheduled" },
        sort: \Event.scheduledDate
    )
    private var events: [Event]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var selectedCategoryID: UUID?
    @State private var showCreateSheet = false
    @State private var eventToDelete: Event?
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var showLimitAlert = false
    @State private var showPremiumView = false

    private static let freeEventLimit = 5

    private var filteredEvents: [Event] {
        var result = events
        if let id = selectedCategoryID {
            result = result.filter { $0.category?.id == id }
        }
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter {
                $0.name.lowercased().contains(query)
                || ($0.category?.name.lowercased().contains(query) ?? false)
                || $0.memo.lowercased().contains(query)
            }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                VStack(spacing: 0) {
                    headerActions

                    if !events.isEmpty {
                        categoryFilter
                            .padding(.top, 8)
                            .padding(.bottom, 16)
                    }

                    if filteredEvents.isEmpty {
                        emptyState
                    } else {
                        eventList
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showCreateSheet) {
                NavigationStack {
                    EventCreatorView()
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { showCreateSheet = false } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Palette.inkSoft)
                                }
                            }
                        }
                }
                .interactiveDismissDisabled()
            }
            .alert("この予定を削除しますか？", isPresented: deleteAlertBinding) {
                Button("削除", role: .destructive) {
                    if let event = eventToDelete {
                        NotificationScheduler.shared.cancelNotifications(for: event)
                        modelContext.delete(event)
                    }
                    eventToDelete = nil
                }
                Button("キャンセル", role: .cancel) {
                    eventToDelete = nil
                }
            } message: {
                Text("通知も取り消されます。")
            }
            .alert("予定の上限に達しました", isPresented: $showLimitAlert) {
                Button("プレミアムを見る") { showPremiumView = true }
                Button("閉じる", role: .cancel) {}
            } message: {
                Text("無料プランでは予定は\(Self.freeEventLimit)件までです。プレミアムにアップグレードすると無制限に登録できます。")
            }
            .sheet(isPresented: $showPremiumView) {
                NavigationStack {
                    PremiumView()
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { showPremiumView = false } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Palette.inkSoft)
                                }
                            }
                        }
                }
            }
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { eventToDelete != nil },
            set: { if !$0 { eventToDelete = nil } }
        )
    }

    // MARK: - Header

    private var headerActions: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center) {
                Spacer()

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

                Button {
                    if !PremiumStore.shared.isUnlocked && events.count >= Self.freeEventLimit {
                        showLimitAlert = true
                    } else {
                        showCreateSheet = true
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Palette.ink)
                        .clipShape(Circle())
                }
            }

            if showSearch {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.inkFaint)
                    TextField("予定名・カテゴリ・メモで検索", text: $searchText)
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
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }

    // MARK: - Empty

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("予定はありません")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.ink)
            Text("＋ボタンから、新しい予定を作成できます")
                .font(.system(size: 14))
                .foregroundStyle(Palette.inkSoft)
            Spacer()
        }
    }

    // MARK: - Event List

    private var eventList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(filteredEvents) { event in
                    NavigationLink {
                        EventDetailView(event: event)
                    } label: {
                        EventCardView(event: event)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            eventToDelete = event
                        } label: {
                            Label("削除", systemImage: "trash")
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
    }

    // MARK: - Category Filter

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

// MARK: - EventCardView

struct EventCardView: View {
    let event: Event

    private var daysLeft: Int { event.scheduledDate.daysFromNow }
    private var isToday: Bool { daysLeft == 0 }
    private var isPast: Bool { daysLeft < 0 }

    private var accentColor: Color {
        categoryColor(from: event.category?.hexColor ?? "#888888")
    }

    var body: some View {
        HStack(alignment: .center) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accentColor)
                    .frame(width: 3, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text(event.name)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(isToday ? .white : Palette.ink)
                    HStack(spacing: 6) {
                        Text(event.scheduledDate.formattedYMD())
                            .font(.system(size: 12))
                            .foregroundStyle(isToday ? .white.opacity(0.5) : Palette.inkSoft)

                        if isPast {
                            Text("経過")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(accentColor.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 0) {
                Text("TODAY")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                    .opacity(isToday ? 1 : 0)
                Text("\(abs(daysLeft))")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(isToday ? .white : Palette.ink)
                Text(isToday ? "" : isPast ? "days ago" : "days")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.inkFaint)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background {
            if isToday {
                ZStack {
                    Color(red: 0.078, green: 0.078, blue: 0.102)
                    Circle()
                        .fill(accentColor)
                        .frame(width: 140, height: 140)
                        .blur(radius: 50)
                        .opacity(0.4)
                        .offset(x: 60, y: -20)
                }
            } else {
                Palette.surface
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(isToday ? 0.15 : 0.06), radius: 12, x: 0, y: 4)
    }
}
