import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab: AppTab = .home
    @State private var keyboardVisible = false
    @State private var notificationOpenedEvent: Event?
    /// アップデート後に1回だけ出すお知らせ
    @State private var pendingNotice: AppNotice?

    private let coordinator = NotificationCoordinator.shared
    /// 起動してから、お知らせを出すまでの間。予定の一覧が見えてから出す。
    private let noticeDelay: Duration = .seconds(1)

    var body: some View {
        currentView
            .safeAreaInset(edge: .bottom) {
                if !keyboardVisible {
                    AppTabBar(selectedTab: $selectedTab)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardVisible = false
            }
            .onChange(of: coordinator.pendingEventID) { _, newID in
                guard let id = newID else { return }
                // シートは同時に1つしか出せない。通知から開いたときは、お知らせを閉じて予定を優先する
                if pendingNotice != nil {
                    pendingNotice = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        openEvent(id: id)
                    }
                } else {
                    openEvent(id: id)
                }
            }
            .task {
                try? await Task.sleep(for: noticeDelay)
                // 通知から開いた直後は予定を見せたいので、お知らせは次に開いたときに回す
                guard notificationOpenedEvent == nil, coordinator.pendingEventID == nil else { return }
                guard let notice = AppNoticeGate.noticeToShow() else { return }
                // 表示した時点で既読にする（閉じ方によらず、出すのは1回だけ）
                AppNoticeGate.markSeen(notice)
                pendingNotice = notice
            }
            .sheet(item: $pendingNotice) { notice in
                AppNoticeSheet(notice: notice) {
                    pendingNotice = nil
                }
            }
            .sheet(item: $notificationOpenedEvent) { event in
                NavigationStack {
                    EventDetailView(event: event)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                notificationOpenedEvent = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.inkSoft)
                            }
                        }
                    }
                }
            }
    }

    /// 通知タップ起点で指定 ID のイベント詳細をモーダルで開く。
    private func openEvent(id: UUID) {
        let descriptor = FetchDescriptor<Event>(
            predicate: #Predicate { $0.id == id }
        )
        if let event = try? modelContext.fetch(descriptor).first {
            notificationOpenedEvent = event
        }
        // 1回開いたらクリア（次回のタップに備える）
        coordinator.pendingEventID = nil
    }

    @ViewBuilder
    private var currentView: some View {
        switch selectedTab {
        case .home:
            HomeView()
        case .recurring:
            RecurringListView()
        case .history:
            HistoryView()
        case .settings:
            SettingsView()
        }
    }
}

private enum AppTab: CaseIterable, Hashable {
    case home
    case recurring
    case history
    case settings

    var title: String {
        switch self {
        case .home: "予定"
        case .recurring: "定期予定"
        case .history: "履歴"
        case .settings: "設定"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "bell"
        case .recurring: "arrow.triangle.2.circlepath"
        case .history: "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }
}

private struct AppTabBar: View {
    @Binding var selectedTab: AppTab
    private let activeColor = Color(red: 0.93, green: 0.58, blue: 0.55)
    private let inactiveColor = Palette.inkSoft

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .background(
            Palette.surface
                .shadow(color: Palette.ink.opacity(0.06), radius: 14, x: 0, y: -4)
                // 背景をホームインジケータ領域まで伸ばし、下端の隙間をなくす
                .ignoresSafeArea(edges: .bottom)
        )
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let isSelected = selectedTab == tab

        return Button {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                selectedTab = tab
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 22, weight: .semibold))
                    .symbolEffectsRemoved()

                Text(tab.title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(isSelected ? activeColor : inactiveColor)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
