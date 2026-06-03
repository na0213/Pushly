import SwiftUI

struct ThemePickerView: View {
    var themeStore = ThemeStore.shared
    @State private var premiumStore = PremiumStore.shared
    @State private var showPremiumPrompt = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(AppTheme.allCases) { theme in
                        themeCard(theme)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle("背景テーマ")
        .navigationBarTitleDisplayMode(.inline)
        .alert("プレミアム機能です", isPresented: $showPremiumPrompt) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("背景テーマの変更にはプレミアムプランが必要です。")
        }
        .task {
            await premiumStore.checkEntitlement()
        }
    }

    private func themeCard(_ theme: AppTheme) -> some View {
        let isSelected = themeStore.current == theme
        let isPremiumLocked = theme.isPremiumOnly && !premiumStore.isUnlocked

        return Button {
            if isPremiumLocked {
                showPremiumPrompt = true
            } else {
                withAnimation(.easeInOut(duration: 0.3)) {
                    themeStore.current = theme
                }
            }
        } label: {
            VStack(spacing: 10) {
                ZStack {
                    if theme == .monotone {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(white: 0.96))
                            .frame(height: 100)
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: theme.previewColors,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(height: 100)
                    }

                    if isPremiumLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.white)
                            .padding(8)
                            .background(.black.opacity(0.3))
                            .clipShape(Circle())
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(.white)
                            .shadow(radius: 4)
                    }
                }

                Text(theme.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ink)
            }
            .padding(10)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? Palette.ink : Palette.line, lineWidth: isSelected ? 2 : 1)
            )
            .shadow(color: Palette.ink.opacity(0.06), radius: 8, x: 0, y: 3)
        }
        .buttonStyle(.plain)
    }

}
