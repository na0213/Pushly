import SwiftUI

/// お知らせの項目（アイコン + 見出し + 説明）。シートと一覧で共通。
struct AppNoticeItemsView: View {
    let items: [AppNoticeItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: item.icon)
                        .font(.system(size: 17))
                        .foregroundStyle(Palette.inkSoft)
                        .frame(width: 26)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Text(item.body)
                            .font(.system(size: 13))
                            .lineSpacing(3)
                            .foregroundStyle(Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// タイトルの下に添える一言（お礼など）。シートと一覧で共通。
struct AppNoticeLeadView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .lineSpacing(3)
            .foregroundStyle(Palette.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Palette.ink.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// アップデート後に1回だけ出すお知らせ。
struct AppNoticeSheet: View {
    let notice: AppNotice
    var onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("バージョン \(notice.version)")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkFaint)
                    Text(notice.title)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                }

                if let lead = notice.lead {
                    AppNoticeLeadView(text: lead)
                }

                AppNoticeItemsView(items: notice.items)

                VStack(spacing: 10) {
                    Button(action: onClose) {
                        Text("OK")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Palette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    Text("設定 > お知らせ から、いつでも読めます")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkFaint)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 20)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// 設定 > アプリ情報 > お知らせ。これまでのお知らせを新しい順に並べる。
struct AppNoticeListView: View {
    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 16) {
                    ForEach(AppNotices.all) { notice in
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("バージョン \(notice.version)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Palette.inkFaint)
                                Text(notice.title)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            if let lead = notice.lead {
                                AppNoticeLeadView(text: lead)
                            }
                            AppNoticeItemsView(items: notice.items)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .background(Palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle("お知らせ")
        .navigationBarTitleDisplayMode(.inline)
    }
}
