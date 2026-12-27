# プロジェクト構造と責務

## 対象とビルド単位

MioWidget は、MyIIJmio の GAPI と補助的な30日履歴を表示する iOS / iPadOS アプリです。SwiftUI のアプリと WidgetKit 拡張が `Shared/` の実装を共有します。独立した macOS アプリターゲットはなく、macOS 用の補助ツールとして SwiftPM の IIJFetcher があります。

| 種別 | 名前 | 役割 |
| --- | --- | --- |
| Xcode プロジェクト | `MioWidget.xcodeproj` | アプリ／拡張の設定 |
| アプリターゲット・共有スキーム | `MioWidget` | `MioWidget.app` を生成し、拡張を組み込む |
| 拡張ターゲット・共有スキーム | `RemainingDataWidget` | ホーム画面・ロック画面ウィジェット、コントロールセンター（iOS 18+） |
| SwiftPM パッケージ | `Tools/IIJFetcher` | 実通信 CLI と本番ロジックのユニットテスト |

アプリと拡張の deployment target は iOS 17 です。パッケージは macOS 13 以降、Swift tools version 6.2 を指定しています。開発環境の OS / Xcode 条件は、利用する Xcode と SDK に合わせて確認してください。

## ディレクトリの地図

```text
MioWidget/
├── MioWidgetApp.swift           # @main、通知 delegate、ショートカット登録
├── ContentView.swift           # AppViewModel 所有、オンボーディング、更新・エラー導線
├── GetDataIntent.swift         # 更新済みデータを JSON として返す App Intent
├── RefreshDataIntent.swift     # 更新・通知判定の App Intent / App Shortcuts
├── SetHighSpeedIntent.swift    # 高速通信をオン・オフ・反転するショートカット用 App Intent
├── Model/AppSection.swift      # タブの識別子と表示名
├── ViewModel/
│   ├── AppViewModel.swift      # 認証入力、設定、取得結果、ユーザー操作の調整
│   ├── AppLoadState.swift      # 待機・読み込み・失敗の区別
│   └── RefreshCoordinator.swift # 更新の合流・直列化・セッション無効化
└── Views/
    ├── Root/MainTabView.swift  # タブ構成と選択
    ├── Onboarding/            # 初回設定と資格情報入力
    ├── Components/            # デザイン、チャート、スクリーンショット保護、フィードバック
    └── Tabs/
        ├── Home/              # 概要、回線カード、残量リング、チャート切替
        ├── Usage/             # 月別／日別、共通回線カード、利用量行、回線ステータス
        ├── Billing/           # 請求概要、グラフ、一覧、明細シートと明細カード
        └── Settings/          # 通知、表示、ログアウト、色選択、デバッグ画面

RemainingDataWidget/           # Provider、表示変換、サイズ別 View、更新操作
Shared/                        # API、モデル、ストレージ、更新方針、通知、時間計算
Tools/IIJFetcher/               # CLI エントリ、本番ソースへのリンク、SwiftPM テスト
Tools/validate.sh              # リポジトリの検証入口
Tests/                         # 共有リンク、チャート復帰、操作経路の構造テスト
docs/                          # API 仕様と設計資料
.github/workflows/             # Discord 通知のみ
```

Xcode は `MioWidget/`、`Shared/`、`RemainingDataWidget/` をファイルシステム同期グループとして扱います。共有コードは独立した framework target ではなく、アプリと拡張の各ターゲットへコンパイルされます。

## アプリの状態と画面

### 状態の所有者

- `ContentView` が `@State` で `AppViewModel` とタブ選択・オンボーディングの提示状態を管理します。
- `AppViewModel` は `@Observable` を使い、各タブが参照する値の変化を SwiftUI に伝えます。設定やログイン情報の編集には `@Bindable` を使います。
- `AppLoadState` と取得済みの `payload` は別々に保持します。読み込み中や失敗時には直前のデータを表示し、ログアウト時には両方をリセットします。
- `RefreshCoordinator` は実行中更新への合流と、目的が異なる更新の順序を管理します。ログアウト時に世代を変更し、進行中・待機中の旧処理を無効化します。
- 設定画面は `AppViewModel` の各設定に `Binding` で接続します。変更があれば `didSet` で保存し、配色や高速通信スイッチの表示設定を変更したときは対象ウィジェットの再読み込みも要求します。

### タブとコンポーネント

| 領域 | 入口と主な責務 |
| --- | --- |
| Home | `HomeDashboardTab` が `DisplayPreferences.homeLineID` で回線カードと月別・日別グラフを絞り込む。選択した回線がなくなったときやログアウト時は全回線に戻す |
| Usage | `UsageListTab` が幅に応じた配置と月別／日別選択を担当。`UsageServiceCard` と `UsageEntryRow` が `UsageEntry` を使って両期間を表示し、警告判定と期間切替はホームのグラフと共有 |
| Billing | `BillingTabView` が請求の取得先の切り替えと明細シートの表示を担当。`BillingHighlightCard`、`BillingBarChart`、`BillSummaryList`、`BillDetailSheet` が責務を分担 |
| 共通の切り替え操作 | ホームと利用量の期間選択（`UsagePeriodSelector`）と、請求の取得先選択は `CapsuleSegmentSelector` を共有。取得処理は各タブで管理 |
| Settings | `SettingsTab` が表示とプライバシーの設定を管理。配色は `ColorSettingsView`、通知は `UsageAlertSettingsSection`、ログアウトは `SettingsLogoutSection` が担当 |
| 通知許可 | `UsageAlertSettingsSection` が許可の取得・照会と表示を担当 |
| デバッグ | `DebugToolsViewModel` が画面表示・再読み込み時にキャッシュとレスポンス を読み取り、表示用に JSON を整形 |

タブの入口で必要な値を読み取り、カードや行には値または Binding を渡します。

## API とデータ変換

| ファイル | 責務 |
| --- | --- |
| `Shared/MyIIJmioAPIClient.swift` | 認証、セッション利用、GAPI エンドポイントの呼び出し順序 |
| `Shared/GAPIHTTPClient.swift` | HTTP リクエスト、レスポンス検証、JSON の読み書き、認証トークンを除くデバッグ記録 |
| `Shared/GAPIResponseModels.swift` | GAPI レスポンスのデコードと回線の重複排除 |
| `Shared/MyIIJmioPayloadMapper.swift` | DTO から `AggregatePayload`、回線、利用量、請求明細への変換 |
| `Shared/IIJModels.swift` | アプリ／ウィジェットで使うドメインモデル |
| `Shared/MemberSiteClient.swift` | GAPI の一時トークンを使った会員サイトへのログイン、30日表・請求の取得 |
| `Shared/WebBilling.swift` | 会員サイトの請求一覧と明細の解析 |
| `Shared/MioAnnouncementsClient.swift` | 認証不要のお知らせの取得、記事リンクの確認、30分間の共有キャッシュ |
| `Shared/DataUsageParser.swift` | 月別・日別共通の `UsageService` と `UsageEntry`、30日表 HTML から数値モデルへの変換、日付・通信量の正規化 |
| `Shared/DailyUsageMerger.swift` | 表の回線照合と GAPI 優先の統合 |
| `Shared/Helpers/ChartDataBuilder.swift` | 表示用チャート点の集計、順序、日付ラベル |

API の URL・パラメータ・レスポンス項目は [iij_endpoints.md](iij_endpoints.md) を参照してください。通信と変換を分けているため、DTO・マッピングは固定データで、HTTP 層は差し替えた `URLSession` のモック応答で検証できます。

## 更新と保存の流れ

### 通常の GAPI 更新

```text
アプリの更新操作 / Widget Provider / App Intent
    ↓
WidgetRefreshService
    ├── 保存済み token または資格情報で認証
    ├── MyIIJmioAPIClient → GAPIHTTPClient
    ├── GAPIResponseModels → MyIIJmioPayloadMapper
    ├── PayloadRefreshPolicy でキャッシュ・補助履歴を調整
    ├── AppGroup.payload へ保存
    ├── WidgetSnapshot(payload:) → AppGroup.snapshot へ保存
    ├── DailyHighSpeedLimit で自動切替を判定し、成功時は対象回線の状態を更新
    └── 新たに取得した値で UsageAlertNotifier を実行
```

`PayloadRefreshPolicy` は通信・認証・保存から独立した計算です。同日のキャッシュ再利用、回線構成の一致判定、残量／日次だけの更新と既存月次・請求の合成、現存回線の補助履歴保持を担います。

`Shared/RefreshAction.swift` の `refreshAndLog` はウィジェットとショートカットの更新結果を記録します。「データを取得」はデバッグ記録用の整形処理で生成した JSON を、記録用の文字数制限をかける前に受け取ります。変換に失敗した場合は更新ログに失敗を記録します。

アプリ側の通常更新と手動更新は GAPI 全体を取得します。ウィジェット更新は条件により残量／日次だけを取得しますが、同日の履歴がない場合・強制更新・月間通知や高速通信の自動オフに新しい履歴が必要な場合・回線構成が変わった場合は全体取得へ切り替えます。

### 30日履歴の更新

「利用量」→「日別」のボタンから `AppViewModel.refresh(.history)` → `WidgetRefreshService.refreshUsageHistory()` → `MemberSiteClient` の順に呼び出します。

- 結果は `AggregatePayload.thirtyDayUsage` に保存し、GAPI の `dailyUsage` や取得日時と混同しません。
- 表の取得前後でアカウントと回線構成を確認し、並行した GAPI 更新を古い payload で巻き戻さないよう、保存直前の最新 payload に履歴を反映します。
- 通常更新、ウィジェット更新、データ取得ショートカットから表を再取得しません。
- 表の取得失敗は、その時点の GAPI データを保持したままエラーとして扱います。

### 会員サイトの請求・高速通信・お知らせ

- 請求の「会員サイト（長期）」は `AppViewModel.webBill` にだけ保存します。ウィジェットとショートカットは引き続き GAPI の請求を参照します。会員サイトの明細は `billNoList` で区別します。
- 30日表・請求一覧・明細は操作ごとに `/frontToken` を取得します。会員サイトの Cookie は一時セッション内でのみ使用し、トークンと会員サイトの応答はデバッグログに残しません。
- 高速通信はアプリとウィジェットが共通の `WidgetRefreshService.setHighSpeed` を呼びます。応答の契約・回線・設定値が一致した場合だけ対象回線を更新し、利用量の取得時刻は進めません。
- 切替制限（429）の場合、アプリは「高速データ通信切替エラー」と1分以上待つ旨を表示します。ウィジェットは対象回線の `highSpeedRetryAfter` まで残り時間を表示し、タイムラインでスイッチに戻します。自動再送はしません。通信断などで結果が不明な場合は、回線情報を再取得するまでウィジェットの操作を「再取得」に限定します。
- お知らせはホームのベルから開く `MioAnnouncementsSheet` と専用ウィジェットから取得します。アカウント情報は送らず、公開データだけを `gapi.announcements.v1` に保存します。記事は `InAppBrowser`（`SFSafariViewController`）で開き、ウィジェットの記事リンクも `handleAnnouncementLinks` が受け取って同じ方法で表示します。

### ストレージ

| ファイル | 保存対象 |
| --- | --- |
| `AppGroup.credentials` / `AppGroup.session` | 型を指定した `CredentialStore` を通して共有 Keychain に資格情報／GAPI セッション |
| `AppGroup.swift` の `DefaultsStore` | 設定とキャッシュの JSON 保存・復元。共有キャッシュは App Group に限定し、日付の保存形式をキーごとに維持 |
| `AppGroup.payload` | `gapi.payload.v2` のアプリ用キャッシュ |
| `AppGroup.snapshot` | `gapi.widget.snapshot.v2` のウィジェット用キャッシュ |
| `AccentColorSettings.store` / `DisplayPreferences.store` / `AppGroup.usageAlerts` | 色・表示・アラート設定 |
| `DebugResponseStore` / `RefreshLogStore` | デバッグ用応答と更新結果の履歴 |

旧形式のアプリ用キャッシュは移行せず、GAPI を再取得します。ウィジェットは先頭回線だけを保存していた旧 v2 も読み込み、実測と区別できない仮の容量や残量は表示しません。デバッグデータには個人の契約・請求・通信量が含まれる可能性があるため、リポジトリへの追加や外部共有の前に内容を確認します。

## ウィジェットの責務

旧来の大きなモデル／画面ファイルではなく、次のように責務を分けて構成しています。

| ファイル | 責務 |
| --- | --- |
| `Shared/WidgetSnapshot.swift` | 回線の選択順・件数、日別と月別の表示期間、旧スナップショットの読み込み |
| `Shared/WidgetSnapshot+Payload.swift` | 回線 ID 別の残量と使用量、契約全体の月別請求額を `AggregatePayload` から抽出 |
| `Shared/AppGroup.swift` | スナップショットの保存・読み込み |
| `Shared/WidgetTimelineSchedule.swift` | 次回更新要求、更新中・成功表示の期限、日本時間の午前0時の日付切り替え。WidgetKit 非依存 |
| `Shared/WidgetRefreshCoordinator.swift` | 同じ拡張プロセス内で重なった自動更新の共有、失敗直後の再取得抑制 |
| `Shared/WidgetUpdate.swift` | 高速通信の切り替えとウィジェットの手動更新で開始時刻を共有。期限切れや別の更新を検出した場合は高速通信の応答を保存しない |
| `Shared/WidgetHighSpeedControl.swift` | コントロールセンター用トグルの回線解決、表示文言、状態別操作判定 |
| `RemainingDataWidget/RemainingDataProvider.swift` | 更新結果／キャッシュから WidgetKit entry と timeline を構成 |
| `RemainingDataWidget/RemainingDataPresentation.swift` | snapshot と設定から表示用の値を組み立て |
| `RemainingDataWidget/RemainingDataHomeViews.swift` | Small／Medium／Large の表示。回線ごとのグラフを最大1／2／4件配置 |
| `RemainingDataWidget/RemainingDataAccessoryViews.swift` | ロック画面アクセサリの表示 |
| `RemainingDataWidget/RemainingDataMeters.swift` | 残量リング、回線間で縦軸をそろえた棒グラフ |
| `RemainingDataWidget/WidgetRefreshControls.swift` | ホーム画面用の更新操作・状態表示 |
| `RemainingDataWidget/RefreshWidgetIntent.swift` | 手動更新とスナップショット状態の同期 |
| `RemainingDataWidget/ConfigurationAppIntent.swift` | ウィジェット・コントロールごとの表示データ、回線候補、配色、高速通信スイッチの表示設定 |
| `RemainingDataWidget/RemainingDataWidget.swift` | ウィジェットとコントロール（iOS 18+）の登録とサイズ別の表示 |
| `RemainingDataWidget/WidgetHighSpeedToggle.swift`、`SetWidgetHighSpeedIntent.swift` | 対象回線と切り替え先の指定、更新中・失敗時の表示 |
| `RemainingDataWidget/MioHighSpeedWidget.swift` | ロック画面専用の高速通信切り替え |
| `RemainingDataWidget/MioHighSpeedControl.swift`、`SetControlHighSpeedIntent.swift` | iOS 18以降のコントロールセンター用高速通信トグル |
| `RemainingDataWidget/MioAnnouncementsWidget.swift` | ホーム画面でのお知らせの表示と記事へのリンク |

ホーム画面の高速通信スイッチは `DisplayPreferences.showsWidgetHighSpeedToggle`（初期値はオフ）に従います。個別に「表示」「非表示」を指定した場合はそちらを優先します。従来のロック画面表示はタップでアプリを開き、高速通信は表示設定の対象外の専用ウィジェットで切り替えます。

自動更新間隔は `WidgetTimelineSchedule.refreshInterval` の30分です。これは WidgetKit に渡す再取得希望時刻であり、30分おきの実行保証ではありません。取得失敗時は保存済みの値を表示します。

- 自動更新は取得から60秒未満のスナップショットを再利用し、同時要求は実行中の処理に合流します。失敗後15秒間は自動再試行を抑えます。手動更新は開始時刻を保存し、2分で更新中の扱いを終了します。古い処理の完了時には新しい更新の状態を消しません。
- 残量・今日・日別グラフの取得時刻は回線別に保存します。残量だけの更新でキャッシュの当日値に新しい時刻を付けません。30日表の取得時は、表示期間内の値を補った場合だけ対応する時刻を進め、月別・請求用の `historyFetchedAt` は変更しません。

## 使いすぎ通知とショートカット

- `UsageAlerts` は新しく取得した当日／当月の高速・低速の通信量の合計が、それぞれの基準を超えた回線を通知対象にします。期間は日本時間です。
- `DailyHighSpeedLimit` は「使いすぎアラート」と「高速通信の自動オフ」がともにオンのとき、当日の高速通信量だけで「日ごとの基準」（MB）に達した回線をオフにします。同じ更新で同じ回線の日別通知と重なった場合は、自動オフの通知にまとめます。
- 自動オフの成功記録は App Group にアカウント・契約・回線ごとに保存し、翌日以降に当日分が基準未満ならオンに戻します。自動オフ後の手動操作で復帰を取り消し、同日は再度オフにしません。切替失敗はデータ更新とは別に記録します。
- `UsageAlertDelivery` は App Group 内の記録とファイルロックを使い、アプリ・Widget・Shortcuts 間の重複登録を抑えます。
- `UsageAlertNotifier` は通知許可、設定、アカウントの整合性を確認してローカル通知を登録します。通知登録の失敗は更新ログへ記録し、成功したデータ更新を失敗へ変更しません。
- 通知は更新時の判定です。モック、欠測、古い期間、30日表だけの取得は通知対象にしません。常時監視や APNs / Firebase サーバーによる通知ではありません。
- `RefreshDataIntent` は更新・ウィジェット再読み込み・通知判定を行います。`GetDataIntent` は同じ更新経路の結果を JSON テキストで返します。`SetHighSpeedIntent` は必要に応じて最新の回線状態を確認したうえで高速通信を切り替え、ウィジェットとコントロールセンターを更新します。
- 「データを取得」は個人情報を返すため端末認証を要求します。資格情報・認証トークンは返しません。`thirtyDayUsage` は既存キャッシュのみを利用します。

通知済み記録は日次／月次の再登録を抑える仕組みであり、OS への登録直後にプロセスが終了する場合まで含めた厳密な一度限り配送の保証ではありません。実機での通知表示とロジックのテスト成功は区別します。

## 変更時に守る不変条件

1. **通常更新は GAPI のみ。** 30日表へのフォールバックや残量差分による当日推定を追加しません。
2. **回線 ID と単位を維持。** 回線は `lineServiceCode` で区別し、日次 MB／月次 GB の変換としきい値比較を混同しません。
3. **GAPI が優先。** 補助履歴は別保存し、同じ日の値は GAPI を優先します。失敗時に既存の正常な payload を消しません。
4. **旧セッションの完了を採用しない。** ログアウト・アカウント変更後に進行中処理が UI や履歴を戻さないよう、世代・資格情報・回線構成の確認を維持します。
5. **グラフの復帰を維持。** データ再構築だけでなく `onAppear` のアニメーション再開を残し、ホーム→別タブ→ホームの実表示を確認します。
6. **通知は新しい値だけ。** 当日／当月の欠測と古い値を除外し、通知登録失敗とデータ取得失敗を区別します。
7. **高速通信の対象回線を固定。** 選択回線が消えても別の回線に切り替え操作を送りません。自動更新の実行時刻を保証しません。
8. **共有ソースのコピーを作らない。** CLI とテストは本番ファイルへの相対リンクで同期し、変更はリンク先の本番ファイルへ行います。
9. **既存データと設定を保持。** 表示コンポーネントの分割でキャッシュキー・保存形式・通知許可・設定の永続化経路を変更しません。

## 検証の入口と証拠の範囲

```bash
# リポジトリルートから。引数省略時は Debug。
Tools/validate.sh Debug
Tools/validate.sh Release
```

このスクリプトはソースリンク確認 → SwiftPM テスト → チャート復帰と操作経路の構造テスト → `git diff --check` → 指定構成の `MioWidget` ビルドを順に実行します。ビルド詳細は `build.log` に保存します。署名設定や選択中の Xcode は実行環境側で整えてください。

- **SwiftPM テスト**: HTTP のモック応答、GAPI DTO・変換、30日表のパース／統合、更新調整、キャッシュ方針、チャート、通知候補・重複抑止、snapshot とタイムライン計算を検証します。IIJmio との実通信は行いません。
- **構造テスト**: `Tests/test_shared_source_links.py`、`Tests/test_usage_chart_lifecycle.py`、`Tests/test_usage_refresh_actions.py`。ソースの結び付きや復帰処理の存在を確認し、画面描画の成功までは保証しません。
- **ビルド**: アプリと拡張のコンパイルを確認します。インストール・起動・実通信・通知表示の証拠とは分けます。
- **モック UI**: `MockPayloadProvider.credentials` を使い、専用シミュレータでホーム、利用量、請求明細、設定、タブ復帰を確認します。GAPI と通知判定は実行されません。
- **実機・実アカウント**: ログイン、GAPI の値、30日表、App Group / Keychain 共有、ホーム画面の更新、ロック画面からの起動、通知、ショートカット出力を個別に確認します。非公開 API の現在の互換性はこの経路で確認します。

固定のテスト件数や特定の Simulator 名を成功条件にせず、実行したコミット・構成・端末・結果と、未検証の範囲を記録してください。

## CI と配布の現状

`.github/workflows/pr-firebase-distribution.yml` は PR 更新の Discord 通知、`release-testflight.yml` は `main` 更新の Discord 通知です。以前の配布経路名がファイル名に残っていますが、現行の内容には Xcode ビルド・ユニットテスト・Firebase 配布・TestFlight アップロードは含まれません。

通知には `DISCORD_WEBHOOK_URL` と Actions の `GITHUB_TOKEN` を使います。配布やリリースは別途署名・アーカイブ・アップロードを管理します。アプリ内で Firebase SDK を利用していないため、`GoogleService-Info.plist` は不要です。
