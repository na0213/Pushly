import SwiftUI
import CloudKit
import UserNotifications

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var iCloudStatus: CKAccountStatus?
    @State private var notificationStatus: UNAuthorizationStatus?

    var body: some View {
        NavigationStack {
            Form {
                syncSection
                notificationSection
                linksSection
                aboutSection
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
            .task {
                await loadStatuses()
            }
        }
    }

    // MARK: - iCloud Sync

    private var syncSection: some View {
        Section {
            HStack {
                Label("iCloud 同期", systemImage: "icloud")
                    .font(.system(size: 15))
                Spacer()
                Text(iCloudStatusText)
                    .font(.system(size: 14))
                    .foregroundStyle(iCloudStatusColor)
            }
        } footer: {
            Text("データは iCloud を通じて自動的に同期されます。")
        }
    }

    private var iCloudStatusText: String {
        switch iCloudStatus {
        case .available:     "有効"
        case .noAccount:     "未ログイン"
        case .restricted:    "制限あり"
        case .couldNotDetermine, .none: "確認中…"
        case .temporarilyUnavailable: "一時的に利用不可"
        @unknown default:    "不明"
        }
    }

    private var iCloudStatusColor: Color {
        switch iCloudStatus {
        case .available: .green
        case .noAccount, .restricted, .temporarilyUnavailable: .orange
        default: Palette.inkSoft
        }
    }

    // MARK: - Notification

    private var notificationSection: some View {
        Section {
            Button {
                openAppSettings()
            } label: {
                HStack {
                    Label("通知", systemImage: "bell.badge")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Text(notificationStatusText)
                        .font(.system(size: 14))
                        .foregroundStyle(notificationStatusColor)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.inkFaint)
                }
            }
        } footer: {
            Text("通知時刻はテンプレートごとに設定できます。タップすると設定アプリを開きます。")
        }
    }

    private var notificationStatusText: String {
        switch notificationStatus {
        case .authorized:    "許可済み"
        case .denied:        "拒否"
        case .provisional:   "仮許可"
        case .ephemeral:     "一時的"
        case .notDetermined, .none: "未設定"
        @unknown default:    "不明"
        }
    }

    private var notificationStatusColor: Color {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: .green
        case .denied: .red
        default: .orange
        }
    }

    // MARK: - Links

    private var linksSection: some View {
        Section("サポート") {
            Link(destination: URL(string: "https://example.com/privacy")!) {
                Label("プライバシーポリシー", systemImage: "hand.raised")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.ink)
            }

            Link(destination: URL(string: "https://example.com/terms")!) {
                Label("利用規約", systemImage: "doc.text")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.ink)
            }

            Link(destination: URL(string: "mailto:natsumikan0213@gmail.com?subject=Pushly%20お問い合わせ")!) {
                Label("お問い合わせ", systemImage: "envelope")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.ink)
            }
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        Section {
            HStack {
                Text("バージョン")
                    .font(.system(size: 15))
                Spacer()
                Text(appVersion)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.inkSoft)
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }

    // MARK: - Helpers

    private func loadStatuses() async {
        do {
            iCloudStatus = try await CKContainer.default().accountStatus()
        } catch {
            iCloudStatus = .couldNotDetermine
        }

        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationStatus = settings.authorizationStatus
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
