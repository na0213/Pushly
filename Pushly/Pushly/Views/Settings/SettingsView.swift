import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("通知時刻はテンプレートごとに設定できます。テンプレート編集画面、または単発予定の作成画面から変更してください。")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
    }
}
