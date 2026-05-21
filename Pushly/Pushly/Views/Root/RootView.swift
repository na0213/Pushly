import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem {
                    Label("予定", systemImage: "bell")
                }

            TemplatesView()
                .tabItem {
                    Label("テンプレート", systemImage: "square.stack")
                }

            HistoryView()
                .tabItem {
                    Label("履歴", systemImage: "archivebox")
                }

            SettingsView()
                .tabItem {
                    Label("設定", systemImage: "gearshape")
                }
        }
        .tint(Palette.ink)
        .symbolEffectsRemoved()
    }
}
