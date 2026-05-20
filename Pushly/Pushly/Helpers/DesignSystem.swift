import SwiftUI

// MARK: - Palette

enum Palette {
    static let bgStart    = Color(red: 0.961, green: 0.929, blue: 0.894)
    static let bgMid      = Color(red: 0.941, green: 0.863, blue: 0.878)
    static let bgEnd      = Color(red: 0.863, green: 0.894, blue: 0.933)
    static let surface    = Color.white
    static let ink        = Color(red: 0.122, green: 0.122, blue: 0.141)
    static let inkSoft    = Color(red: 0.420, green: 0.420, blue: 0.470)
    static let inkFaint   = Color(red: 0.647, green: 0.647, blue: 0.690)
    static let line       = Color.black.opacity(0.06)
    static let lineStrong = Color.black.opacity(0.12)
    static let premium    = Color(red: 0.769, green: 0.451, blue: 0.541)
    static let accentWarm = Color(red: 0.851, green: 0.604, blue: 0.478)
    static let accentCool = Color(red: 0.541, green: 0.643, blue: 0.769)
}

// MARK: - App Background

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Palette.bgStart, Palette.bgMid, Palette.bgEnd],
                startPoint: .top,
                endPoint: .bottom
            )
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: Palette.bgStart, location: 0),
                        .init(color: Palette.bgMid, location: 0.45),
                        .init(color: Palette.bgEnd, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }

            RadialGradient(
                colors: [Palette.bgStart.opacity(0.6), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 500
            )

            RadialGradient(
                colors: [Palette.bgMid.opacity(0.4), .clear],
                center: UnitPoint(x: 0.85, y: 0.5),
                startRadius: 0,
                endRadius: 400
            )

            RadialGradient(
                colors: [Palette.bgEnd.opacity(0.5), .clear],
                center: UnitPoint(x: 0.15, y: 0.9),
                startRadius: 0,
                endRadius: 450
            )
        }
        .ignoresSafeArea()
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
