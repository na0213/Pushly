import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var showFirstDeleteAlert = false
    @State private var showSecondDeleteAlert = false
    @State private var showDeleteCompletedAlert = false
    #if DEBUG
    @State private var premiumStore = PremiumStore.shared
    #endif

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
                        dangerSection
                        #if DEBUG
                        debugSection
                        #endif
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    .padding(.bottom, 100)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("すべてのデータを削除しますか？", isPresented: $showFirstDeleteAlert) {
                Button("続行", role: .destructive) {
                    showSecondDeleteAlert = true
                }
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text("予定・ストック・カテゴリ・画像などすべてのデータが削除されます。この操作は取り消せません。")
            }
            .alert("最終確認", isPresented: $showSecondDeleteAlert) {
                Button("完全に削除", role: .destructive) {
                    DataEraser.eraseAllData(context: modelContext)
                    showDeleteCompletedAlert = true
                }
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text("iCloud に保存されているデータも削除されます。同じ Apple ID の他の端末からも消えます。")
            }
            .alert("削除しました", isPresented: $showDeleteCompletedAlert) {
                Button("閉じる", role: .cancel) {}
            } message: {
                Text("すべてのデータを削除しました。iCloud への同期が完了するまで数秒〜1分かかることがあります。")
            }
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

            VStack(spacing: 0) {
                NavigationLink {
                    ThemePickerView()
                } label: {
                    settingsRowContentWithValue(
                        icon: "paintpalette",
                        title: "背景テーマ",
                        value: ThemeStore.shared.current.displayName
                    )
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 48)

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.inkSoft)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("ウィジェット")
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.ink)
                        Text("ホーム画面のウィジェットを長押し →「ウィジェットを編集」で、背景を「テーマに追従」または「白（ミニマル）」に切り替えられます。")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
        }
    }

    /// カード内行（タイトル + 値 + 矢印、背景なし版）
    private func settingsRowContentWithValue(icon: String, title: String, value: String) -> some View {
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
        .contentShape(Rectangle())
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

            VStack(spacing: 0) {
                Button {
                    showCategoryManager = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "folder")
                            .font(.system(size: 16))
                            .foregroundStyle(Palette.inkSoft)
                            .frame(width: 28)

                        Text("カテゴリ管理")
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.ink)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.inkFaint)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 48)

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "icloud")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.inkSoft)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("iCloud バックアップ")
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.ink)
                        Text("データは iCloud に自動でバックアップされ、同じ Apple ID の端末間で同期されます。")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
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
                Link(destination: URL(string: "https://forms.gle/XTbUb7naELHbpYJ87")!) {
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

    // MARK: - Danger Zone

    private var dangerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("データ操作")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
                .padding(.leading, 4)

            Button {
                showFirstDeleteAlert = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "trash")
                        .font(.system(size: 16))
                        .foregroundStyle(.red)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("すべてのデータを削除")
                            .font(.system(size: 15))
                            .foregroundStyle(.red)
                        Text("予定・ストック・カテゴリ・画像をすべて削除します。")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.inkFaint)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Debug (Debug ビルド限定 / 本番には含まれない)

    #if DEBUG
    private var debugSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("開発用（DEBUGのみ）")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
                .padding(.leading, 4)

            HStack(spacing: 12) {
                Image(systemName: "lock.open.trianglebadge.exclamationmark")
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.inkSoft)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text("未購入状態をシミュレート")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.ink)
                    Text("ONで購入前の見え方を確認できます。この機能は本番ビルドには含まれません。")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { premiumStore.debugSimulateUnpurchased },
                    set: { premiumStore.debugSimulateUnpurchased = $0 }
                ))
                .labelsHidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
        }
    }
    #endif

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
        .contentShape(Rectangle())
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
