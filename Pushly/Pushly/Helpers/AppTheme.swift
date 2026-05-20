import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case standard
    case monotone
    case yellow
    case blue
    case cream
    case green

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard: "スタンダード"
        case .monotone: "モノトーン"
        case .yellow:   "イエロー"
        case .blue:     "ブルー"
        case .cream:    "クリーム"
        case .green:    "グリーン"
        }
    }

    var bgColors: (start: Color, mid: Color, end: Color) {
        switch self {
        case .standard:
            (Color(red: 0.961, green: 0.929, blue: 0.894),
             Color(red: 0.941, green: 0.863, blue: 0.878),
             Color(red: 0.863, green: 0.894, blue: 0.933))
        case .monotone:
            (Color(white: 0.96),
             Color(white: 0.94),
             Color(white: 0.92))
        case .yellow:
            (Color(red: 0.988, green: 0.965, blue: 0.878),
             Color(red: 0.965, green: 0.906, blue: 0.820),
             Color(red: 0.945, green: 0.878, blue: 0.863))
        case .blue:
            (Color(red: 0.878, green: 0.929, blue: 0.969),
             Color(red: 0.847, green: 0.878, blue: 0.949),
             Color(red: 0.890, green: 0.863, blue: 0.933))
        case .cream:
            (Color(red: 0.984, green: 0.973, blue: 0.949),
             Color(red: 0.973, green: 0.953, blue: 0.918),
             Color(red: 0.961, green: 0.937, blue: 0.910))
        case .green:
            (Color(red: 0.890, green: 0.949, blue: 0.898),
             Color(red: 0.859, green: 0.922, blue: 0.878),
             Color(red: 0.871, green: 0.906, blue: 0.937))
        }
    }

    var previewColors: [Color] {
        let c = bgColors
        return [c.start, c.mid, c.end]
    }

    var isPremiumOnly: Bool {
        self != .standard
    }
}

@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    var current: AppTheme {
        didSet {
            UserDefaults.standard.set(current.rawValue, forKey: "appTheme")
        }
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: "appTheme") ?? AppTheme.standard.rawValue
        self.current = AppTheme(rawValue: raw) ?? .standard
    }
}
