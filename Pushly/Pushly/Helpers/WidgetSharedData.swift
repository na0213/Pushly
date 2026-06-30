import Foundation
import SwiftUI

/// App Group の識別子（メインアプリ・Widget Extension で共有）
enum WidgetSharedConstants {
    static let appGroupID = "group.com.natomi.Pushly"
    static let snapshotFileName = "widget_snapshot.json"
    static let widgetKind = "PushlyWidget"

    /// App Group 上に保存する選択中テーマの rawValue キー
    static let themeKey = "appTheme"

    /// メインアプリ・Widget で共有する UserDefaults
    static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    /// 現在 App Group に保存されているテーマ rawValue（未設定なら standard）
    static var currentThemeRawValue: String {
        sharedDefaults?.string(forKey: themeKey) ?? "standard"
    }
}

/// テーマ rawValue から背景グラデーションの3色を返す。
/// アプリ本体（AppTheme）と Widget の両方が参照する単一情報源。
enum WidgetThemePalette {
    static func colors(for rawValue: String) -> (start: Color, mid: Color, end: Color) {
        switch rawValue {
        case "monotone":
            (Color(white: 0.96),
             Color(white: 0.94),
             Color(white: 0.92))
        case "warm":
            (Color(red: 1.000, green: 0.983, blue: 0.943),
             Color(red: 0.996, green: 0.918, blue: 0.835),
             Color(red: 0.980, green: 0.859, blue: 0.804))
        case "honey":
            (Color(red: 1.000, green: 0.994, blue: 0.961),
             Color(red: 0.996, green: 0.959, blue: 0.884),
             Color(red: 0.986, green: 0.928, blue: 0.907))
        case "mist":
            (Color(red: 0.941, green: 0.979, blue: 1.000),
             Color(red: 0.878, green: 0.935, blue: 0.992),
             Color(red: 0.923, green: 0.882, blue: 0.978))
        case "leaf":
            (Color(red: 0.920, green: 0.981, blue: 0.914),
             Color(red: 0.865, green: 0.949, blue: 0.881),
             Color(red: 0.984, green: 0.961, blue: 0.832))
        default: // standard
            (Color(red: 0.961, green: 0.929, blue: 0.894),
             Color(red: 0.941, green: 0.863, blue: 0.878),
             Color(red: 0.863, green: 0.894, blue: 0.933))
        }
    }
}

/// Widget に渡す予定1件分のスナップショット
struct WidgetEventSnapshot: Codable, Hashable {
    let id: UUID
    let name: String
    let scheduledDate: Date
    let categoryName: String
    let categoryHexColor: String
}

extension WidgetEventSnapshot {
    private static let mediumFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "M月d日(E)"
        return f
    }()

    private static let shortFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "M/d"
        return f
    }()

    /// 「6月30日(月)」形式
    var scheduledDateLabel: String { Self.mediumFormatter.string(from: scheduledDate) }

    /// 「6/30」形式（省スペース用）
    var scheduledDateShort: String { Self.shortFormatter.string(from: scheduledDate) }
}

/// Widget に渡す全体のスナップショット
struct WidgetSnapshot: Codable {
    let events: [WidgetEventSnapshot]
    let updatedAt: Date

    static let empty = WidgetSnapshot(events: [], updatedAt: .now)
}

/// App Group 共有コンテナ上のスナップショットファイル URL
extension WidgetSharedConstants {
    static var snapshotURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(snapshotFileName)
    }
}
