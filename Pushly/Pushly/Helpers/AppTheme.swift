import SwiftUI
import WidgetKit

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
        case .standard: "Standard"
        case .monotone: "Monotone"
        case .warm:     "Warm"
        case .honey:    "Honey"
        case .mist:     "Mist"
        case .leaf:     "Leaf"
        }
    }

    var bgColors: (start: Color, mid: Color, end: Color) {
        // 色の定義は Widget と共有する単一情報源（WidgetThemePalette）に集約
        WidgetThemePalette.colors(for: rawValue)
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
            syncToWidget()
        }
    }

    /// 選択中テーマを App Group に書き出し、Widget を再描画させる
    private func syncToWidget() {
        WidgetSharedConstants.sharedDefaults?.set(current.rawValue, forKey: WidgetSharedConstants.themeKey)
        WidgetCenter.shared.reloadAllTimelines()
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
        // 起動時に App Group へ初期値を反映（Widget が確実に読めるように）
        WidgetSharedConstants.sharedDefaults?.set(self.current.rawValue, forKey: WidgetSharedConstants.themeKey)
    }
}
