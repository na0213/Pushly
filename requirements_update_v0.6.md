# Pushly 要件定義書 v0.6 差分

v0.5 (`Pushly_要件定義書_v0.5.docx`) からの変更内容のみ記載。後日 v0.6 docx に統合する想定。

最終更新: 2026-06-01

---

## 1. 変更の背景

v0.5 では「ストック」が以下2つの役割を混在させていた:

1. **経過時間の把握**（健康診断など、次回日付未定だが「前回からどれくらい経った」を知りたい）
2. **周期的な予定の再作成テンプレート**（サブスクなど、毎月同じ予定を作る）

実運用で問題が出る:
- サブスクのような頻繁なサイクルだと、毎回「ストックから予定作成」が必要で手間
- 「日付未定の経過チェック」と「日付確定の自動繰り返し」は本来別概念

→ v0.6 でこの2役割を分離し、ストックを廃止する。

---

## 2. 概念モデルの再整理

| 種別 | 日付 | 周期 | 自動化 | ユースケース |
|------|------|------|--------|------------|
| **予定** (scheduled) | 確定 | なし | なし | 単発の予定 |
| **定期予定** (recurring) | 確定 | あり | 完了+次回作成を自動 | サブスク、家賃、自動引き落とし |
| **経過通知** (elapsed) | 完了済予定に付帯 | 単発 | なし（1回鳴って終わり） | 健康診断、車検、美容院 |

「経過通知」は独立した概念ではなく、**完了した予定に付くオプション**として実装する（履歴エントリのプロパティ）。

---

## 3. 廃止される機能

### ストック (Reminder)

- `EventStatus.reminder` を廃止（互換性のため列挙体には残すが、新規生成しない / 起動時に削除）
- 「ストック」タブを廃止し「定期予定」タブに差し替え
- ストック関連 View (`ReminderListView`, `ReminderCardView`) を削除
- 既存ストックデータは v0.6 リリース時に削除（テストユーザー不在のため移行不要）

---

## 4. データモデル変更

```swift
enum EventStatus {
    case scheduled
    case completed
    case reminder    // v0.6 で廃止扱い (起動時マイグレーションで削除される)
    case recurring   // 新規
}

// Event に追加
var recurringIntervalMonths: Int?       // 周期（月単位）。.recurring の Event だけ意味を持つ
var recurringAnchorDay: Int?            // 毎サイクルの発生日（月末を超えたら月末日にフォールバック）
var recurringSourceID: UUID?            // 直前のサイクルへのリンク（重複検出にも使用）
var elapsedNotificationFireDate: Date?  // 経過通知の発火日時 (.completed の Event だけ意味を持つ)
```

すべて optional + デフォルト値 nil（CLAUDE.md の SwiftData/CloudKit 規約に準拠）。

---

## 5. 新規機能

### 5.1 定期予定 (Recurring)

**挙動**:

1. 予定完了画面で「03 定期予定として登録」を選択
2. 周期（〇ヶ月ごと）と発生日（〇日）を指定して保存
3. 元の予定は `.completed` で履歴へ
4. 同設定で `.recurring` の Event を作成（テンプレート的存在）
5. アプリ起動時 / フォアグラウンド復帰時 / バックグラウンド更新時にチェック:
   - `status = .recurring` で `scheduledDate <= 今日` のものを検出
   - 該当 Event を `.completed` にして履歴へ
   - 同内容で次回発生日（今日 + intervalMonths の anchorDay）で新規 `.recurring` Event を作成
   - 月末日を超える anchorDay は月末日にフォールバック（例: 1/31 + 1ヶ月 → 2/28 or 2/29）
6. ホームに自動表示（カードに「**定期**」テキストラベル + 循環アイコン）
7. 履歴の予定別 (SeriesDetailView) でも「定期スケジュール有効」案内カードで重複作成を抑止

**定期予定タブ**:
- `status = .recurring` の Event 一覧
- 周期・発生日・通知・名前等の編集可能（後述）
- スワイプ削除で完全削除（次回も含めて消える）

**自動完了タイミング**:
- アプリ起動時（CloudKit 同期待ち 3秒のあと）
- フォアグラウンド復帰時（同上、3秒遅延）
- `BGAppRefreshTask` (1日1回程度、iOS の判断)

### 5.2 経過通知 (Elapsed Notification)

**挙動**:

1. 予定完了画面で「02 経過通知」を選択
2. 「〇ヶ月後」を指定して「通知ありで保存」をタップ
3. 該当 Event を `.completed` にして履歴へ、`elapsedNotificationFireDate = 完了日 + 指定月数` を保存
4. `NotificationScheduler` が **1回限り** 通知をスケジュール
   - 通知文言: `「<予定名>：前回から〇ヶ月経ちました」`（〇は実数を埋め込む）
5. 通知タップ → 履歴詳細画面に遷移（モーダル）
6. 履歴詳細画面の「**新しい予定として作成**」ボタンから次回予定を作成可能
7. 履歴一覧（タイムライン・予定別とも）に「次回通知: yyyy.MM.dd」バッジ表示

**1回限り**: 次の完了時に再度設定するのが前提。

### 5.3 定期予定の編集 (Phase 5)

`EventCreatorView` に `.recurringEdit(Event)` モードを追加して再利用:

- **編集可能項目**: 名前・カテゴリ・通知ルール・通知時刻・メモ・URL・金額・**周期 (〇ヶ月ごと)**・**発生日 (〇日)**
- **編集不可**: scheduledDate は周期+発生日から自動算出（読み取り専用プレビュー）
- 完了ボタンは表示しない（テンプレートは完了させない）

**周期変更時の `scheduledDate` 再計算ロジック**:
- `anchorDay` が初期値から変わったとき → `scheduledDate` = 今日以降で最初に該当する anchorDay の日付
- `intervalMonths` だけ変えた場合 → `scheduledDate` 不変（次回はそのまま、その後のサイクルで新 interval 適用）
- 何も変えずに保存 → 不変

### 5.4 定期を解除 (Phase 5)

定期予定の編集画面に「定期を解除」ボタン。タップで:

- `status` を `.recurring` → `.scheduled` に
- `recurringIntervalMonths` / `recurringAnchorDay` / `recurringSourceID` を `nil` に
- `scheduledDate` は保持（次回予定として単発で残す）
- 通知ルールは継続（5日前など）

これで「次回1回だけは予定として残す + その後の自動繰り返しは停止」というグレースフルな解除が可能。完全削除はスワイプ削除 (既存) でカバー。

### 5.5 履歴詳細での編集 (完了済予定のみ)

履歴詳細画面では編集メニュー（鉛筆アイコン）は出さない。代わりに以下のフィールドを **インラインで編集可能**:

| フィールド | 編集方法 |
|----------|---------|
| 金額 | タップ→数字入力→保存 |
| メモ | タップ→テキストエリア→保存 |
| 画像 | 各画像の右上「×」→確認アラート→削除 |

編集不可（表示のみ）:
- 予定名 / カテゴリ / 日付 / URL

**履歴に通知ルール（5日前など）は表示しない**。

経過通知の発火予定/済表示と「新しい予定として作成」ボタンは別途表示。

### 5.6 履歴からの「新しい予定として作成」と重複防止

完了済予定の詳細に「**＋ 新しい予定として作成**」ボタン。タップで `EventCreatorView(copyingFrom:)` を pre-filled で開く。

ただし、**同名+同カテゴリのアクティブな `.recurring` が存在する場合は表示しない**。代わりに「定期スケジュール有効」案内カードを表示し、重複作成を防ぐ。

履歴の「予定別」表示 (SeriesDetailView) でも同じロジックを適用:
- アクティブ .recurring があれば「次回の予定を作成」ボタンを「定期スケジュール有効」案内カードに置き換え

### 5.7 過去日の予定作成許可

通知の必須要件を緩和:

- **未来日**: 通知 1つ以上 ON 必須（既存通り）
- **過去日 / 全通知タイミングが過去**: 通知不要で保存可能、警告文表示

過去日で作成された予定は `.scheduled` として保存され、ホームに「経過」バッジ付きで表示される。必要に応じてユーザーが手動で完了して履歴へ移動。

ユースケース: サブスク履歴の遡入力、忘れた予定の事後記録など。

---

## 6. UI 変更

### 6.1 タブ構成

```
変更前: 予定 / ストック / 履歴 / 設定
変更後: 予定 / 定期予定 / 履歴 / 設定
```

タブ数は4のまま。

### 6.2 予定完了画面の選択肢（4択）

| No | 選択肢 | 挙動 |
|----|--------|------|
| 01 | 次回の予定を作成する | 同設定で新しい予定日を指定して、新規予定を作成。元の予定は完了扱い |
| 02 | 経過通知 | `〇ヶ月後` を指定 → `[通知ありで保存]` のみ。元の予定は完了扱い + 経過通知をスケジュール |
| 03 | 定期予定として登録 | 周期と発生日を指定 → 自動繰り返し化。元の予定は完了扱い |
| 04 | 何もせず終了 | 完了扱いのみ。通知なし |

**v0.5 からの変更点**:
- 02 を「次回通知」→「**経過通知**」にリネーム
- 02 から「**通知なしで保存**」ボタンを削除（04 と挙動が同じ）
- 03 に「**定期予定として登録**」を新規追加
- 旧 03「何もせず終了」は 04 に繰り下げ

### 6.3 ホームでの定期予定の識別

- `.recurring` の予定カードに「**定期**」バッジ（循環アイコン+「定期」テキスト）
- バッジは予定詳細画面 (`EventDetailView`) の hero card にも表示（カテゴリ名の横）
- 履歴詳細でも「過去に定期由来の completed (`recurringIntervalMonths != nil`)」なら表示

### 6.4 通知タップ → アプリ起動時の遷移

`UNUserNotificationCenterDelegate` を実装し、通知 `userInfo` の `eventID` を読み取って該当イベントの詳細を**モーダル**で開く:

- `.scheduled` / `.completed` → `EventDetailView`
- `.recurring` → `EventCreatorView(editingRecurring:)`（編集画面）

通常通知 (5日前など) の `userInfo` にも `eventID` を含めることで、同じ動線で開ける。

---

## 7. データ移行

**テストユーザー不在のため、既存ストックデータ（`status = .reminder`）は単純削除**。

実装:
- v0.6 アプリ起動時の初期化処理 (`deleteReminderEventsIfNeeded`) で `statusRaw == "reminder"` の Event を全削除
- 関連する `NotificationRule` は cascade delete
- UserDefaults フラグで1回限り実行
- 移行UI は不要

---

## 8. CloudKit 同期との整合性（Phase 6）

複数端末（iPhone + iPad など）で同じ iCloud アカウントを使うときの定期予定の**重複処理レース**を防ぐ:

### 対策1: 起動時の同期待ち

- アプリ起動時（`task` フック）に処理開始まで **3秒の遅延**
- フォアグラウンド復帰時 (`scenePhase == .active`) も同じく3秒遅延
- これにより CloudKit からの同期がほぼ反映された状態で処理開始

### 対策2: successor チェック

`RecurringScheduler.advance` で新しい `.recurring` を作成する前に、`recurringSourceID == 当該イベントID` の `.recurring` が既に存在するか確認。

- 既に存在 → 他端末で処理済み → ローカルでは event を `.completed` にするだけ、successor は作らない
- 存在しない → 通常通り advance

### 対策3: 後処理での重複掃除

`deduplicateRecurringEvents` 関数:
- すべての `.recurring` を `(name, categoryID)` でグルーピング
- 同グループに2件以上あれば、`scheduledDate` が最も早い1件を残して他を削除
- 起動時 + フォアグラウンド復帰時に実行

3つの対策を組み合わせることで、レース状況でも最終的に1件に収束する。

---

## 9. 通知文言

### 経過通知
```
タイトル: Pushly
本文: <予定名>：前回から〇ヶ月経ちました
```
〇は `completedAt` から `elapsedNotificationFireDate` までの月数を実数で埋め込む（`Calendar.dateComponents`）。算出不能時は「〇」のままフォールバック。

### 定期予定の通知
- 自動作成された `.recurring` 予定は、テンプレートの通知ルール（5日前・前日など）を継承
- 文言は v0.5 の通常予定通知と同じ

---

## 10. Info.plist の追加要件 (Phase 3)

`BGAppRefreshTask` を使うため、以下を追加:

```xml
<key>UIBackgroundModes</key>
<array>
    <string>remote-notification</string>
    <string>fetch</string>
    <string>processing</string>
</array>
<key>BGTaskSchedulerPermittedIdentifiers</key>
<array>
    <string>com.natomi.Pushly.recurringRefresh</string>
</array>
```

---

## 11. 実装済みファイル一覧

**新規ファイル**:
- `Helpers/RecurringScheduler.swift` - 自動完了+再作成 + dedup ロジック
- `Helpers/NotificationCoordinator.swift` - 通知タップルーティング
- `Views/Recurring/RecurringListView.swift` - 定期予定タブ
- `requirements_update_v0.6.md` - 本ドキュメント

**主な変更**:
- `Models/Event.swift` - フィールド + status case 追加
- `PushlyApp.swift` - delegate設定、起動時遅延、scenePhase フック、BGTask 登録
- `Helpers/DataMigrator.swift` - reminder データ削除マイグレーション
- `Helpers/NotificationScheduler.swift` - 経過通知スケジュール、userInfo に eventID
- `Views/Home/HomeView.swift` - .recurring を query 対象に、RecurringBadge 表示
- `Views/Events/EventCreatorView.swift` - `.recurringEdit` モード + 定期解除 + 過去日許可
- `Views/Events/EventDetailView.swift` - 4択完了シート、履歴のメモ/画像編集、定期マーク、定期有効時のボタン抑制
- `Views/Events/CompletionSheet.swift` - 4択 UI
- `Views/History/HistoryTimelineView.swift` - 経過通知バッジ
- `Views/History/SeriesDetailView.swift` - 経過通知バッジ + 定期スケジュール有効時のボタン抑制
- `Views/Root/RootView.swift` - タブ差し替え + 通知タップでモーダル表示
- `Pushly/Info.plist` - BGTask 設定

**削除**:
- `Views/Reminders/ReminderListView.swift` （+ 親ディレクトリ）

---

## 12. 設計判断 / 将来課題

### 12.1 v0.6 リリース時点で「対応済」と判定する課題

#### CloudKit 重複処理の許容範囲

**判定: 3段防御で v0.6 リリース可（§ 8 で実装済）**

理由:
- Pushly の現実的なユースケース（個人ユーザー、1〜3台の端末）では、3段防御が99%以上のケースをカバー
- 失敗シナリオ（複数端末を3秒以内に同時起動 + 同期遅延）は稀
- 万一重複が発生しても、次回起動時の `deduplicateRecurringEvents` で自動回復
- 完全ロック（CKShare ベースの分散ロック等）は MVP には過剰

仮にユーザーが多端末で激しく使うようになった場合の対応:
- v0.7 以降で `lastProcessedAt` トークンによる楽観的ロックを追加検討
- 必要に応じて CKShare ロックレコードを導入

### 12.2 v0.7 以降に持ち越す改善項目

1. **共通フォーム化** (デザイン負債): `EventCreatorView` が多モードで肥大化（約1000行）。
   - 動作は安定しており、v0.6 のリリースには影響なし
   - v0.7 で機能追加する際に `NotificationRulesEditor` を別ファイル化、状態管理を整理予定
   - 今リファクタするとリグレッションリスクのみ増えるため延期

2. **「履歴をまとめて遡入力」UI**: 現状は1件ずつ過去日で手動作成。バルク入力 UI があるとサブスク移行ユーザーが楽
3. **経過通知の繰り返し設定**: 現状は1回限り。「年1回」など定期化する選択肢
4. **CloudKit の本格的な分散制御**: 12.1 の通り MVP では不要だが、将来需要があれば対応

---

## 13. テスト観点（v0.6 リリース前チェックリスト）

- [ ] ストックを使っていたユーザーのデータが起動時に削除される
- [ ] 通常予定の作成・完了・履歴遷移が動く（既存機能リグレッション）
- [ ] 4択完了シートのすべての選択肢が動く
- [ ] 定期予定の自動完了+再作成が翌日 / 翌月で動く
- [ ] 経過通知が指定日に発火する
- [ ] 通知タップで該当イベントの詳細がモーダルで開く
- [ ] `.recurring` 通知タップで編集画面が開く
- [ ] 履歴のメモ・画像編集が保存される
- [ ] 過去日で予定を作成し保存できる（通知必須エラーなし）
- [ ] 定期予定が有効な時、履歴詳細・予定別で「新規作成」ボタンが抑制される
- [ ] 定期を解除すると `.scheduled` に変わり、ホームに通常予定として残る
- [ ] 月末日 (31, 30) を anchorDay にしたとき、2月などで月末日にフォールバック
- [ ] CloudKit 同期: 同じ iCloud で別端末を順に開いて、重複が発生しないこと（または最終的に dedup で1件になること）
