import SwiftUI

struct HistoryView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                Text("履歴")
                    .font(.displayLg)
                    .foregroundStyle(Palette.ink)
            }
            .navigationTitle("履歴")
        }
    }
}
