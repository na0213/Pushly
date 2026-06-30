import SwiftUI
import StoreKit
import SwiftData

struct PremiumView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var store = PremiumStore.shared

    private let features: [(icon: String, title: String, description: String)] = [
        ("bell.badge", "予定をいくつでも", "5件の上限がなくなります。"),
        ("paintpalette", "背景テーマ", "6色から選べます。"),
        ("photo", "画像を添付", "予定ごとに最大5枚まで保存できます。"),
        ("chart.line.uptrend.xyaxis", "履歴をふり返る", "回数や間隔をまとめて確認できます。"),
        ("sparkles", "今後随時追加予定", "プレミアム機能は今後もアップデートで追加されていきます。一度の購入で、新機能もすべて利用可能です。"),
    ]

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 24) {
                    hero

                    statusBadge

                    featureList

                    // 買い切り未所持のときだけ購入導線を出す。
                    if !store.isUnlocked {
                        purchaseSection
                        restoreButton
                        disclosureText
                        legalLinks
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle("プレミアム")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            store.clearError()
            await store.loadProduct()
            await store.checkEntitlement()
        }
        .onDisappear {
            store.clearError()
        }
        .onChange(of: store.isUnlocked) { _, _ in
            WidgetDataWriter.updateSnapshot(context: modelContext)
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: 12) {
            Image(systemName: "crown.fill")
                .font(.system(size: 48))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(red: 0.85, green: 0.65, blue: 0.35), Color(red: 0.95, green: 0.80, blue: 0.45)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Text("Pushly Premium")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)

            Text("大切な予定を、ずっと逃さない。\nワンコインで、これからもずっと。")
                .font(.system(size: 14))
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 12)
    }

    // MARK: - Status Badge

    @ViewBuilder
    private var statusBadge: some View {
        if store.isLifetime {
            badgeView(icon: "checkmark.seal.fill", text: "購入済み")
        }
    }

    private func badgeView(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.green)
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.green.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Features

    private var featureList: some View {
        VStack(spacing: 0) {
            ForEach(Array(features.enumerated()), id: \.offset) { index, feature in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: feature.icon)
                        .font(.system(size: 18))
                        .foregroundStyle(Palette.premium)
                        .frame(width: 36, height: 36)
                        .background(Palette.premium.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(feature.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Text(feature.description)
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.vertical, 14)

                if index < features.count - 1 {
                    Divider()
                }
            }
        }
        .padding(.horizontal, 16)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    // MARK: - Purchase

    private var purchaseSection: some View {
        VStack(spacing: 8) {
            Text(store.lifetimeProduct?.displayPrice ?? "¥500")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)

            Text("ワンコイン・一度だけ・サブスクなし")
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)
                .padding(.bottom, 4)

            purchaseButton
        }
    }

    private var purchaseButton: some View {
        VStack(spacing: 8) {
            Button {
                Task { await store.purchaseLifetime() }
            } label: {
                Group {
                    if store.isPurchasing {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Text("購入する")
                    }
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: [Palette.ink, Color(red: 0.20, green: 0.20, blue: 0.25)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .disabled(store.lifetimeProduct == nil || store.isPurchasing)

            if let error = store.errorMessage {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: - Restore

    private var restoreButton: some View {
        VStack(spacing: 6) {
            Button {
                Task { await store.restore() }
            } label: {
                Text("購入を復元する")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.inkSoft)
            }

            Text("App Store の購入履歴から Premium 状態を復元します。予定・履歴データは復元されません。")
                .font(.system(size: 11))
                .foregroundStyle(Palette.inkFaint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Disclosure

    private var disclosureText: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("買い切りプランについて")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.inkSoft)
            Text("・一度の購入で、追加課金は一切ありません。")
            Text("・月額・自動更新はありません。")
            Text("・購入状態は「購入を復元する」から復元できます。")
            Text("・予定・履歴データは、設定のバックアップから復元してください。")
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.inkSoft)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    // MARK: - Legal Links

    private var legalLinks: some View {
        HStack(spacing: 16) {
            Link("利用規約", destination: URL(string: "https://www.pushly-app.info/terms")!)
            Text("・")
                .foregroundStyle(Palette.inkFaint)
            Link("プライバシーポリシー", destination: URL(string: "https://www.pushly-app.info/privacy")!)
        }
        .font(.system(size: 12))
        .foregroundStyle(Palette.inkSoft)
        .padding(.top, 4)
    }
}
