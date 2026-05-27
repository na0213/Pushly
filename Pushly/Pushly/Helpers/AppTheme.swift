import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case standard
    case monotone
    case warm
    case honey
    case mist
    case leaf

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard: "スタンダード"
        case .monotone: "モノトーン"
        case .warm:     "ウォーム"
        case .honey:    "ハニー"
        case .mist:     "ミスト"
        case .leaf:     "リーフ"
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
        case .warm:
            (Color(red: 0.965, green: 0.941, blue: 0.918),
             Color(red: 0.965, green: 0.922, blue: 0.902),
             Color(red: 0.961, green: 0.902, blue: 0.886))
        case .honey:
            (Color(red: 0.994, green: 0.983, blue: 0.939),
             Color(red: 0.983, green: 0.953, blue: 0.910),
             Color(red: 0.973, green: 0.939, blue: 0.932))
        case .mist:
            (Color(red: 0.939, green: 0.965, blue: 0.985),
             Color(red: 0.924, green: 0.939, blue: 0.975),
             Color(red: 0.945, green: 0.932, blue: 0.967))
        case .leaf:
            (Color(red: 0.945, green: 0.975, blue: 0.949),
             Color(red: 0.930, green: 0.961, blue: 0.939),
             Color(red: 0.936, green: 0.953, blue: 0.969))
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

    private static let legacyMapping: [String: String] = [
        "yellow": AppTheme.honey.rawValue,
        "blue": AppTheme.mist.rawValue,
        "green": AppTheme.leaf.rawValue,
    ]

    private init() {
        var raw = UserDefaults.standard.string(forKey: "appTheme") ?? AppTheme.standard.rawValue
        if let mapped = Self.legacyMapping[raw] {
            raw = mapped
            UserDefaults.standard.set(raw, forKey: "appTheme")
        }
        self.current = AppTheme(rawValue: raw) ?? .standard
    }
}
