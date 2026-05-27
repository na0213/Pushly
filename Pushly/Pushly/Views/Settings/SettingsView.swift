import SwiftUI

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(spacing: 16) {
                        premiumCard
                        appearanceSection
                        dataSection
                        supportSection
                        aboutSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    .padding(.bottom, 100)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Premium Card

    private var premiumCard: some View {
        NavigationLink {
            PremiumView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(red: 0.85, green: 0.65, blue: 0.35), Color(red: 0.95, green: 0.80, blue: 0.45)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Pushly Premium")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("すべての機能を解放する")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(16)
            .background(Palette.ink)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("外観")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
                .padding(.leading, 4)

            NavigationLink {
                ThemePickerView()
            } label: {
                settingsRow(icon: "paintpalette", title: "背景テーマ", value: ThemeStore.shared.current.displayName)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Data

    @State private var showCategoryManager = false

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("データ管理")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
                .padding(.leading, 4)

            Button {
                showCategoryManager = true
            } label: {
                settingsRow(icon: "folder", title: "カテゴリ管理", value: "")
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showCategoryManager) {
                CategoryManagerView()
            }
        }
    }

    // MARK: - Support

    private var supportSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("サポート")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
                .padding(.leading, 4)

            VStack(spacing: 0) {
                Link(destination: URL(string: "mailto:natsumikan0213@gmail.com?subject=Pushly%20お問い合わせ")!) {
                    settingsRowContent(icon: "envelope", title: "お問い合わせ")
                }

                Divider().padding(.leading, 48)

                Link(destination: URL(string: "https://www.pushly-app.info/privacy")!) {
                    settingsRowContent(icon: "hand.raised", title: "プライバシーポリシー")
                }

                Divider().padding(.leading, 48)

                Link(destination: URL(string: "https://www.pushly-app.info/terms")!) {
                    settingsRowContent(icon: "doc.text", title: "利用規約")
                }

                Divider().padding(.leading, 48)

                Link(destination: URL(string: "https://www.pushly-app.info/legal")!) {
                    settingsRowContent(icon: "building.columns", title: "特定商取引法に基づく表記")
                }
            }
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("アプリ情報")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
                .padding(.leading, 4)

            HStack {
                Image(systemName: "info.circle")
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.inkSoft)
                    .frame(width: 28)

                Text("バージョン")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.ink)

                Spacer()

                Text(appVersion)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
        }
    }

    // MARK: - Helpers

    private func settingsRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(Palette.inkSoft)
                .frame(width: 28)

            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(Palette.ink)

            Spacer()

            Text(value)
                .font(.system(size: 14))
                .foregroundStyle(Palette.inkSoft)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    private func settingsRowContent(icon: String, title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(Palette.inkSoft)
                .frame(width: 28)

            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(Palette.ink)

            Spacer()

            Image(systemName: "arrow.up.right")
                .font(.system(size: 11))
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }
}
