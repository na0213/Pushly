//
//  WidgetConfigIntents.swift
//  PushlyWidget
//
//  ウィジェット長押し→編集 で選べる設定項目の定義
//

import AppIntents
import WidgetKit

// MARK: - 背景スタイル選択肢

enum WidgetBackgroundStyle: String, AppEnum {
    case themeFollow
    case white

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "背景スタイル")
    }

    static var caseDisplayRepresentations: [WidgetBackgroundStyle: DisplayRepresentation] = [
        .themeFollow: DisplayRepresentation(title: "テーマに追従"),
        .white: DisplayRepresentation(title: "白（ミニマル）"),
    ]
}

// MARK: - ウィジェット設定 Intent

/// ウィジェット長押し→編集 で表示される設定
struct PushlyWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "ウィジェット設定"
    static var description = IntentDescription("背景スタイルをカスタマイズできます。")

    @Parameter(title: "背景", default: .themeFollow)
    var backgroundStyle: WidgetBackgroundStyle

    init() {}
}
