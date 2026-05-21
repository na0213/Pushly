import SwiftUI

struct RootView: View {
    @State private var selectedTab: AppTab = .home

    var body: some View {
        currentView
            .safeAreaInset(edge: .bottom) {
                AppTabBar(selectedTab: $selectedTab)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
    }

    @ViewBuilder
    private var currentView: some View {
        switch selectedTab {
        case .home:
            HomeView()
        case .templates:
            TemplatesView()
        case .history:
            HistoryView()
        case .settings:
            SettingsView()
        }
    }
}

private enum AppTab: CaseIterable, Hashable {
    case home
    case templates
    case history
    case settings

    var title: String {
        switch self {
        case .home: "予定"
        case .templates: "テンプレート"
        case .history: "履歴"
        case .settings: "設定"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "bell"
        case .templates: "square.stack"
        case .history: "archivebox"
        case .settings: "gearshape"
        }
    }
}

private struct AppTabBar: View {
    @Binding var selectedTab: AppTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(.white.opacity(0.55), lineWidth: 1)
        )
        .shadow(color: Palette.ink.opacity(0.08), radius: 18, x: 0, y: 6)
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
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(isSelected ? Palette.ink.opacity(0.08) : Color.clear)
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
