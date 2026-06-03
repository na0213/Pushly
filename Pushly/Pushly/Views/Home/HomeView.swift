import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<Event> { $0.statusRaw == "scheduled" || $0.statusRaw == "recurring" },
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
    @State private var pastExpanded = false
    @State private var premiumStore = PremiumStore.shared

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
                        modelContext.delete(event)
                        try? modelContext.save()
                        Task { await NotificationPlanner.rebuild(context: modelContext) }
                    }
                    eventToDelete = nil
                }
                Button("キャンセル", role: .cancel) {
                    eventToDelete = nil
                }
            } message: {
                Text("通知も取り消されます。完全に削除されて復元できません。")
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
            .task {
                await premiumStore.checkEntitlement()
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
                    if !premiumStore.isUnlocked && events.count >= Self.freeEventLimit {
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

    private static let compactRingThreshold = 5

    private var pastEvents: [Event] {
        filteredEvents.filter { $0.scheduledDate.daysFromNow < 0 }
    }

    private var todayEvents: [Event] {
        filteredEvents.filter { $0.scheduledDate.daysFromNow == 0 }
    }

    private var futureEvents: [Event] {
        filteredEvents.filter { $0.scheduledDate.daysFromNow > 0 }
    }

    private enum ListItem: Identifiable {
        case pastHeader(count: Int, expanded: Bool)
        case pastEvent(Event)
        case todayHeader
        case todayEvent(Event)
        case monthHeader(key: String, text: String)
        case event(event: Event, style: EventCardView.DisplayStyle)

        var id: String {
            switch self {
            case .pastHeader: return "past-header"
            case .pastEvent(let e): return "past-\(e.id.uuidString)"
            case .todayHeader: return "today-header"
            case .todayEvent(let e): return "today-\(e.id.uuidString)"
            case .monthHeader(let key, _): return "month-\(key)"
            case .event(let e, _): return "event-\(e.id.uuidString)"
            }
        }
    }

    private var listItems: [ListItem] {
        var items: [ListItem] = []

        // 経過した予定（折りたたみ式）
        if !pastEvents.isEmpty {
            items.append(.pastHeader(count: pastEvents.count, expanded: pastExpanded))
            if pastExpanded {
                for event in pastEvents {
                    items.append(.pastEvent(event))
                }
            }
        }

        // Today
        if !todayEvents.isEmpty {
            items.append(.todayHeader)
            for event in todayEvents {
                items.append(.todayEvent(event))
            }
        }

        // 月別の今後
        let groups = monthGroups(for: futureEvents)
        var futureIndex = 0
        for group in groups {
            items.append(.monthHeader(key: group.key, text: monthHeaderText(for: group.key)))
            for event in group.events {
                let style: EventCardView.DisplayStyle = futureIndex < Self.compactRingThreshold ? .ring : .dot
                items.append(.event(event: event, style: style))
                futureIndex += 1
            }
        }

        return items
    }

    private var eventList: some View {
        List {
            ForEach(listItems) { item in
                switch item {
                case .pastHeader(let count, let expanded):
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            pastExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text("経過した予定")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.inkFaint)
                                .textCase(.uppercase)
                            Text("(\(count))")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.inkFaint)
                            Spacer()
                            Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.inkFaint)
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 2, trailing: 24))

                case .pastEvent(let event):
                    NavigationLink {
                        EventDetailView(event: event)
                    } label: {
                        FeaturedEventCard(event: event, style: .overdue)
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            eventToDelete = event
                        } label: {
                            Label("削除", systemImage: "trash")
                        }
                    }

                case .todayHeader:
                    Text("Today")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.inkFaint)
                        .textCase(.uppercase)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 2, trailing: 20))

                case .todayEvent(let event):
                    NavigationLink {
                        EventDetailView(event: event)
                    } label: {
                        FeaturedEventCard(event: event, style: .today)
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            eventToDelete = event
                        } label: {
                            Label("削除", systemImage: "trash")
                        }
                    }

                case .monthHeader(_, let text):
                    Text(text)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.inkFaint)
                        .textCase(.uppercase)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 2, trailing: 20))

                case .event(let event, let style):
                    NavigationLink {
                        EventDetailView(event: event)
                    } label: {
                        EventCardView(event: event, displayStyle: style)
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            eventToDelete = event
                        } label: {
                            Label("削除", systemImage: "trash")
                        }
                    }
                }
            }
            Color.clear
                .frame(height: 80)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private struct MonthGroup {
        let key: String  // "2026-05" 形式
        let year: Int
        let month: Int
        let events: [Event]
    }

    private func monthGroups(for events: [Event]) -> [MonthGroup] {
        let cal = Calendar.current
        var groups: [String: [Event]] = [:]
        var order: [(key: String, year: Int, month: Int)] = []

        for event in events {
            let comps = cal.dateComponents([.year, .month], from: event.scheduledDate)
            guard let y = comps.year, let m = comps.month else { continue }
            let key = String(format: "%04d-%02d", y, m)
            if groups[key] == nil {
                groups[key] = []
                order.append((key: key, year: y, month: m))
            }
            groups[key]?.append(event)
        }

        return order.map { MonthGroup(key: $0.key, year: $0.year, month: $0.month, events: groups[$0.key] ?? []) }
    }

    private func monthHeaderText(for key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]) else { return "" }
        let currentYear = Calendar.current.component(.year, from: .now)
        return y == currentYear ? "\(m)月" : "\(y)年\(m)月"
    }

    // MARK: - Category Filter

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

// MARK: - RecurringBadge

/// 定期予定 (.recurring) を識別する小さなバッジ。
struct RecurringBadge: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 8, weight: .bold))
            Text("定期")
                .font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(Palette.inkSoft)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Palette.ink.opacity(0.06))
        .clipShape(Capsule())
    }
}

// MARK: - Cycle Progress

/// scheduledDate に近づくほど 0→1 に埋まる進捗。
/// reminderIntervalMonths があればそれを 1 サイクル分とみなし、なければ 30 日基準。
func cycleProgress(for event: Event) -> Double {
    let totalDays: Double
    if let months = event.reminderIntervalMonths, months > 0 {
        totalDays = Double(months) * 30.0
    } else {
        totalDays = 30.0
    }
    let days = Double(event.scheduledDate.daysFromNow)
    if days <= 0 { return 1.0 }
    let progress = 1.0 - (days / totalDays)
    return max(0.0, min(1.0, progress))
}

// MARK: - CycleProgressRing

struct CycleProgressRing<Center: View>: View {
    let progress: Double
    let color: Color
    let trackColor: Color
    let lineWidth: CGFloat
    let size: CGFloat
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            Circle()
                .stroke(trackColor, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, progress))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            center()
        }
        .frame(width: size, height: size)
    }
}

// MARK: - FeaturedEventCard

struct FeaturedEventCard: View {
    enum Style {
        case today
        case overdue
    }

    let event: Event
    let style: Style

    private var daysLeft: Int { event.scheduledDate.daysFromNow }
    private var categoryAccent: Color {
        categoryColor(from: event.category?.hexColor ?? "#888888")
    }

    /// 経過予定用の赤系アクセント
    private var overdueColor: Color {
        Color(red: 0.95, green: 0.42, blue: 0.36) // #f26b5c
    }

    /// カードの枠線色（今日=カテゴリ色、経過=赤）
    private var borderColor: Color {
        switch style {
        case .today: return categoryAccent
        case .overdue: return overdueColor
        }
    }

    private var eyebrowText: String {
        switch style {
        case .today: return "today"
        case .overdue: return "overdue"
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(eyebrowText)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(borderColor)
                    .textCase(.lowercase)

                HStack(spacing: 8) {
                    Text(event.name)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(2)

                    if event.status == .recurring {
                        RecurringBadge()
                    }
                }

                HStack(spacing: 6) {
                    if let categoryName = event.category?.name {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(categoryAccent)
                                .frame(width: 6, height: 6)
                            Text(categoryName)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Palette.inkSoft)
                        }
                    }
                    Text(event.scheduledDate.formattedYMD())
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkFaint)
                }
            }

            Spacer(minLength: 8)

            CycleProgressRing(
                progress: 1.0,
                color: borderColor,
                trackColor: Palette.line,
                lineWidth: 4,
                size: 88
            ) {
                ringCenter
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 20)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(borderColor, lineWidth: 1.5)
        )
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    @ViewBuilder
    private var ringCenter: some View {
        switch style {
        case .today:
            VStack(spacing: 0) {
                Text("0")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                Text("days")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Palette.inkFaint)
            }
        case .overdue:
            VStack(spacing: 0) {
                Text("\(abs(daysLeft))")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(overdueColor)
                Text("ago")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Palette.inkFaint)
            }
        }
    }
}

// MARK: - EventCardView

struct EventCardView: View {
    enum DisplayStyle {
        case ring  // 上位行：小さなリング + 数字
        case dot   // 下位行：左にカラードット、右に数字のみ
    }

    let event: Event
    var displayStyle: DisplayStyle = .ring

    private var daysLeft: Int { event.scheduledDate.daysFromNow }
    private var isPast: Bool { daysLeft < 0 }
    private var isRecurring: Bool { event.status == .recurring }

    private var accentColor: Color {
        categoryColor(from: event.category?.hexColor ?? "#888888")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            leadingAccessory

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(event.name)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.ink)

                    if isRecurring {
                        RecurringBadge()
                    }
                }
                HStack(spacing: 6) {
                    Text(event.scheduledDate.formattedYMD())
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkSoft)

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

            Spacer()

            trailingAccessory
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    @ViewBuilder
    private var leadingAccessory: some View {
        switch displayStyle {
        case .ring:
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(accentColor)
                .frame(width: 3, height: 36)
        case .dot:
            Circle()
                .fill(accentColor)
                .frame(width: 10, height: 10)
        }
    }

    @ViewBuilder
    private var trailingAccessory: some View {
        switch displayStyle {
        case .ring:
            CycleProgressRing(
                progress: cycleProgress(for: event),
                color: accentColor,
                trackColor: Palette.line,
                lineWidth: 2.5,
                size: 44
            ) {
                Text("\(abs(daysLeft))")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink)
            }
        case .dot:
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(abs(daysLeft))")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                Text(isPast ? "ago" : "d")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.inkFaint)
            }
        }
    }
}
