import SwiftUI
import StoreKit

struct PremiumView: View {
    @Environment(\.dismiss) private var dismiss
    private var store = PremiumStore.shared

    private let features: [(icon: String, title: String, description: String)] = [
        ("bell.badge", "無制限の予定登録", "無料プランの5件制限を解除し、予定をいくつでも登録できます。"),
        ("paintpalette", "背景カラーテーマ", "5種類のカラーテーマで、アプリの雰囲気を自分好みにカスタマイズできます。"),
        ("list.clipboard", "リマインド無制限", "繰り返し発生する予定をリマインドリストに無制限に保存できます。"),
        ("chart.line.uptrend.xyaxis", "履歴の詳細分析", "過去の予定を一覧で振り返り、累計回数・金額推移・平均間隔などを確認できます。"),
        ("icloud", "iCloud バックアップ", "デバイスを買い替えても、データは自動的に復元されます。"),
    ]

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 24) {
                    hero

                    if store.isUnlocked {
                        purchasedBadge
                    }

                    featureList

                    if !store.isUnlocked {
                        purchaseSection
                        restoreButton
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
            await store.loadProduct()
            await store.checkEntitlement()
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

            Text("すべての機能を解放して\nもっと便利に使いましょう")
                .font(.system(size: 14))
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 12)
    }

    // MARK: - Purchased Badge

    private var purchasedBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(.green)
            Text("プレミアム購入済み")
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
            Button {
                Task { await store.purchase() }
            } label: {
                Group {
                    if store.isPurchasing {
                        ProgressView()
                            .tint(.white)
                    } else if let product = store.product {
                        Text("\(product.displayPrice) で購入（買い切り）")
                    } else {
                        Text("読み込み中...")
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
            .disabled(store.product == nil || store.isPurchasing)

            Text("一度の購入ですべての機能が永久に使えます")
                .font(.system(size: 11))
                .foregroundStyle(Palette.inkFaint)

            if let error = store.errorMessage {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: - Restore

    private var restoreButton: some View {
        Button {
            Task { await store.restore() }
        } label: {
            Text("購入を復元する")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Palette.inkSoft)
        }
    }
}
