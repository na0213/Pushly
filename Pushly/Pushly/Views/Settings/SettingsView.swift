import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var showFirstDeleteAlert = false
    @State private var showSecondDeleteAlert = false
    @State private var showDeleteCompletedAlert = false
    @State private var showBackupExporter = false
    @State private var showBackupImporter = false
    @State private var showImportConfirm = false
    @State private var backupDocument = PushlyBackupDocument()
    @State private var pendingImportData: Data?
    @State private var backupMessage: String?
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
                        privacySection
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
                Text("この端末内の予定・履歴・カテゴリ・画像などが削除されます。事前にバックアップを書き出しておくと復元できます。")
            }
            .alert("削除しました", isPresented: $showDeleteCompletedAlert) {
                Button("閉じる", role: .cancel) {}
            } message: {
                Text("すべてのデータを削除しました。")
            }
            .alert("バックアップ", isPresented: backupMessageBinding) {
                Button("OK", role: .cancel) { backupMessage = nil }
            } message: {
                Text(backupMessage ?? "")
            }
            .alert("バックアップから復元しますか？", isPresented: $showImportConfirm) {
                Button("復元", role: .destructive) {
                    importPendingBackup()
                }
                Button("キャンセル", role: .cancel) {
                    pendingImportData = nil
                }
            } message: {
                Text("現在の予定・履歴・カテゴリ・通知ルールはバックアップの内容で置き換えられます。")
            }
            .fileExporter(
                isPresented: $showBackupExporter,
                document: backupDocument,
                contentType: .zip,
                defaultFilename: backupFilename
            ) { result in
                if case .failure(let error) = result {
                    backupMessage = "書き出しに失敗しました: \(error.localizedDescription)"
                }
            }
            .fileImporter(
                isPresented: $showBackupImporter,
                allowedContentTypes: [.zip, .json],
                allowsMultipleSelection: false
            ) { result in
                handleImportSelection(result)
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

                Divider().padding(.leading, 48)

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "circle.dashed")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.inkSoft)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("リングの見かた")
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.ink)
                        Text("予定日まで30日を切ると、一覧の丸いリングに色がつき、当日に近づくほど伸びていきます。30日以上先の予定では、まだ色はつきません。")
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

                Button {
                    exportBackup()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 16))
                            .foregroundStyle(Palette.inkSoft)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("バックアップを書き出し")
                                .font(.system(size: 15))
                                .foregroundStyle(Palette.ink)
                            Text("予定・履歴・定期予定・カテゴリ・通知設定・画像をZIPファイルに保存します。")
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
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 48)

                Button {
                    showBackupImporter = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 16))
                            .foregroundStyle(Palette.inkSoft)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("バックアップから復元")
                                .font(.system(size: 15))
                                .foregroundStyle(Palette.ink)
                            Text("書き出したZIPファイルから予定・履歴・画像を復元します。現在のデータは置き換えられます。")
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
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 48)

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "archivebox")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.inkSoft)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("バックアップ")
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.ink)
                        Text("購入の復元では予定・履歴データは戻りません。機種変更や再インストールに備えて、バックアップを書き出してください。")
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

    // MARK: - Privacy

    private var privacySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("プライバシー")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
                .padding(.leading, 4)

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.premium)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 4) {
                    Text("あなたのデータは、あなたのもの")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text("予定や画像は、あなたの端末内にだけ保存されます。外部サーバーには一切送信しません。広告もトラッキングもありません。")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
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
                NavigationLink {
                    HelpView()
                } label: {
                    settingsRowContent(icon: "questionmark.circle", title: "困ったときは", opensExternally: false)
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 48)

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

            VStack(spacing: 0) {
                NavigationLink {
                    AppNoticeListView()
                } label: {
                    settingsRowContent(icon: "megaphone", title: "お知らせ", opensExternally: false)
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 48)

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
            }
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

    /// カード内行（タイトル + 矢印）。`opensExternally` は Safari などアプリの外を開く行。
    private func settingsRowContent(icon: String, title: String, opensExternally: Bool = true) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(Palette.inkSoft)
                .frame(width: 28)

            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(Palette.ink)

            Spacer()

            Image(systemName: opensExternally ? "arrow.up.right" : "chevron.right")
                .font(opensExternally ? .system(size: 11) : .system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }

    private var backupFilename: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return "Pushly-Backup-\(formatter.string(from: .now)).zip"
    }

    private var backupMessageBinding: Binding<Bool> {
        Binding(
            get: { backupMessage != nil },
            set: { if !$0 { backupMessage = nil } }
        )
    }

    private func exportBackup() {
        do {
            let data = try BackupManager.exportArchiveData(context: modelContext)
            backupDocument = PushlyBackupDocument(data: data)
            showBackupExporter = true
        } catch {
            backupMessage = "バックアップの作成に失敗しました: \(error.localizedDescription)"
        }
    }

    private func handleImportSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let needsAccess = url.startAccessingSecurityScopedResource()
            defer {
                if needsAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                pendingImportData = try Data(contentsOf: url)
                showImportConfirm = true
            } catch {
                backupMessage = "バックアップを読み込めませんでした: \(error.localizedDescription)"
            }
        case .failure(let error):
            backupMessage = "バックアップを選択できませんでした: \(error.localizedDescription)"
        }
    }

    private func importPendingBackup() {
        guard let data = pendingImportData else { return }
        do {
            try BackupManager.importData(data, context: modelContext)
            pendingImportData = nil
            backupMessage = "バックアップから復元しました。"
        } catch {
            backupMessage = "復元に失敗しました: \(error.localizedDescription)"
        }
    }
}
