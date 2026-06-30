import SwiftUI
import UIKit

// MARK: - Palette

enum Palette {
    static var bgStart: Color { ThemeStore.shared.current.bgColors.start }
    static var bgMid:   Color { ThemeStore.shared.current.bgColors.mid }
    static var bgEnd:   Color { ThemeStore.shared.current.bgColors.end }
    static let surface    = Color.white
    static let ink        = Color(red: 0.122, green: 0.122, blue: 0.141)
    static let inkSoft    = Color(red: 0.420, green: 0.420, blue: 0.470)
    static let inkFaint   = Color(red: 0.540, green: 0.540, blue: 0.585)
    static let line       = Color.black.opacity(0.06)
    static let lineStrong = Color.black.opacity(0.12)
    static let premium    = Color(red: 0.769, green: 0.451, blue: 0.541)
    static let accentWarm = Color(red: 0.851, green: 0.604, blue: 0.478)
    static let accentCool = Color(red: 0.541, green: 0.643, blue: 0.769)
}

// MARK: - SelectableText

/// 指でドラッグして「一部だけ」選択・コピーできるテキスト。
///
/// SwiftUI の `Text` + `.textSelection(.enabled)` はテキスト全体を1ブロックでしか
/// 選択できず、ハンドルをドラッグした部分選択ができない。そのため編集不可・選択可の
/// `UITextView` を薄くラップして、標準の範囲選択 UI を使えるようにする。
struct SelectableText: UIViewRepresentable {
    let text: String
    var fontSize: CGFloat = 14
    var textColor: UIColor = UIColor(Palette.ink)

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isSelectable = true        // 選択・コピーは可能
        textView.isScrollEnabled = false    // SwiftUI 側で高さを確定させる
        textView.backgroundColor = .clear
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.dataDetectorTypes = []     // 自動リンク検出はしない（通信・解析なし）
        textView.adjustsFontForContentSizeCategory = true
        textView.setContentCompressionResistancePriority(.required, for: .vertical)
        textView.setContentHuggingPriority(.required, for: .vertical)
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        uiView.text = text
        uiView.font = .systemFont(ofSize: fontSize)
        uiView.textColor = textColor
    }

    /// isScrollEnabled = false の UITextView の高さを、与えられた幅から算出する。
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? uiView.bounds.width
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fitting.height)
    }
}

// MARK: - App Background

struct AppBackground: View {
    var themeStore = ThemeStore.shared

    var body: some View {
        let theme = themeStore.current
        let colors = theme.bgColors
        if theme == .monotone {
            colors.start
                .ignoresSafeArea()
        } else {
            ZStack {
                LinearGradient(
                    colors: [colors.start, colors.mid, colors.end],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [colors.start.opacity(0.6), .clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 500
                )

                RadialGradient(
                    colors: [colors.mid.opacity(0.4), .clear],
                    center: UnitPoint(x: 0.85, y: 0.5),
                    startRadius: 0,
                    endRadius: 400
                )

                RadialGradient(
                    colors: [colors.end.opacity(0.5), .clear],
                    center: UnitPoint(x: 0.15, y: 0.9),
                    startRadius: 0,
                    endRadius: 450
                )
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - Card Modifiers

struct CardStyleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Palette.line, lineWidth: 1)
            )
            .shadow(
                color: Palette.ink.opacity(0.08),
                radius: 30, x: 0, y: 10
            )
    }
}

struct DarkCardStyleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(20)
            .foregroundStyle(.white)
            .background(Palette.ink)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

extension View {
    func cardStyle() -> some View {
        modifier(CardStyleModifier())
    }

    func darkCardStyle() -> some View {
        modifier(DarkCardStyleModifier())
    }
}

// MARK: - Button Styles

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(Palette.ink)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Palette.lineStrong, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

// MARK: - Category Colors

let CATEGORY_COLOR_PALETTE: [String] = [
    "#d96b52", "#e8a23d", "#c4a256", "#8aa66a",
    "#5fa0a8", "#6b8fb8", "#8d7bc4", "#b56fae",
    "#d97a9b", "#8d8d95", "#5a6d75", "#3d4047",
    "#a0856e", "#7a9474", "#c08a5a", "#9b6fa8",
]

func categoryColor(from hex: String) -> Color {
    var h = hex
    if h.hasPrefix("#") { h.removeFirst() }
    guard h.count == 6, let rgb = UInt64(h, radix: 16) else { return .gray }
    return Color(
        red:   Double((rgb >> 16) & 0xFF) / 255,
        green: Double((rgb >> 8)  & 0xFF) / 255,
        blue:  Double( rgb        & 0xFF) / 255
    )
}

// MARK: - Typography

extension Font {
    static let displayLg = Font.system(size: 28, weight: .bold, design: .rounded)
    static let displayMd = Font.system(size: 22, weight: .semibold, design: .rounded)
    static let countdown = Font.system(size: 64, weight: .bold, design: .rounded)
    static let eyebrow   = Font.system(size: 10, weight: .medium)
}

// MARK: - Empty State

/// 吹き出しのしっぽ（上向きの小さな三角）。
private struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))      // 頂点（上）
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))   // 左下
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))   // 右下
        path.closeSubpath()
        return path
    }
}

/// 各タブ（予定・定期予定・履歴）共通の空状態表示。
/// タイトルは通常テキスト、説明文だけを白い吹き出しに入れて読みやすくする。
///
/// 3画面でレイアウトを揃えるため：
/// - タイトルは画面高さの一定割合に「上アンカー」（説明文の長さに依存せず縦位置が固定）
/// - 吹き出しは文字数によらず一定幅（説明文が長いとカードが下に伸びる）
/// 配置側では ZStack 直下（全画面）に置くこと。
struct EmptyStateView: View {
    let title: String
    let message: String

    /// タイトル上端を画面高さの何割の位置に置くか
    private let titleTopRatio: CGFloat = 0.32

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 14) {
                Text(title)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink)

                // 説明文だけを吹き出しに（しっぽは上＝タイトル向き）
                VStack(spacing: -1) {
                    BubbleTail()
                        .fill(Palette.surface)
                        .frame(width: 18, height: 9)

                    Text(message)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)   // 文字数によらず一定幅・左揃え
                        .padding(.vertical, 14)
                        .padding(.horizontal, 20)
                        .background(Palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .shadow(color: Palette.ink.opacity(0.07), radius: 18, x: 0, y: 8)

                Spacer(minLength: 0)
            }
            .padding(.top, geo.size.height * titleTopRatio)
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}
