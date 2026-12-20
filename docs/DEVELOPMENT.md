# MioWidgetのビルドと検証

アプリを使う方は[インストールと使い方](../README.md)をご覧ください。ここでは、このリポジトリからアプリとウィジェットをビルドする手順を説明します。

## Xcodeで起動する

iOS SDKとSwift 6.2以降を備えたXcodeを使います。アプリの実行にはiOS 17以降の実機またはシミュレータが必要です。テスト用のSwiftパッケージはmacOS 13以降が対象です。

1. リポジトリを取得してXcodeプロジェクトを開きます。

   ```bash
   git clone https://github.com/yyyywaiwai/MioWidget.git
   cd MioWidget
   open MioWidget.xcodeproj
   ```

2. アプリの `MioWidget` と拡張の `RemainingDataWidget` で署名を設定し、App GroupsとKeychain Sharingを有効にします。
3. [アプリ](../MioWidget/MioWidget.entitlements)と[拡張](../RemainingDataWidget/RemainingDataWidget.entitlements)の両方で、App GroupとKeychainのアクセスグループを[Shared/AppGroup.swift](../Shared/AppGroup.swift)の設定に合わせます。
4. スキーム `MioWidget` を選んで実行します。生成されるアプリは `MioWidget.app` です。ウィジェットを確認する場合は `RemainingDataWidget` を選びます。

サンプルデータで画面を確認するには、専用のシミュレータで[MockPayloadProvider](../Shared/MockPayloadProvider.swift)の `credentials` を使ってログインします。保存済みのログイン情報に影響するため、普段使うアカウントとは環境を分けてください。サンプルデータの更新時はIIJmioとの通信も使いすぎの通知判定も行いません。

## テストとビルド

リポジトリのルートで、確認したい構成のコマンドを実行します。引数を省くとDebugになります。

```bash
Tools/validate.sh Debug
Tools/validate.sh Release
```

[検証スクリプト](../Tools/validate.sh)は次の順に実行し、失敗した時点で停止します。ビルドの出力はルートの `build.log` に残ります。

1. `python3 Tests/test_shared_source_links.py` で共有ソースへの相対リンクを検査します。
2. `swift test --package-path Tools/IIJFetcher` で通信処理やデータ変換、通知判定などをテストします。実アカウントには接続しません。
3. `python3 Tests/test_usage_chart_lifecycle.py` と `python3 Tests/test_usage_refresh_actions.py` で、グラフの再表示、30日表の手動取得、高速通信の対象回線を検査します。
4. `git diff --check` で差分の空白エラーを確認します。
5. `xcodebuild` でアプリとウィジェットをビルドします。

シミュレータを指定してビルドする場合は、1行目の出力にある端末IDで `SIMULATOR_ID` を置き換えてください。

```bash
xcodebuild -project MioWidget.xcodeproj -scheme MioWidget -showdestinations
xcodebuild -project MioWidget.xcodeproj -scheme MioWidget -configuration Debug \
  -destination 'platform=iOS Simulator,id=SIMULATOR_ID' build
```

## 画面と実機での確認

- サンプルデータで、タブの移動、ホームに戻ったときのグラフの再表示、日別・月別の切り替え、請求明細の月の切り替え、設定の保存を確認します。
- 「利用量」→「日別」のボタンでだけ30日表が取得されること、「請求」→「会員サイト（長期）」で古い明細を開けることを確認します。
- ホームは小型端末の縦・横ともに、標準文字サイズで月別・日別グラフの下端がタブバーに隠れないことを確認します。「全回線」のカードを横に送っても合計が変わらないこと、更新ボタン横のベルからお知らせを開閉できることも確認します。
- ホーム画面のウィジェットは初期状態で高速通信スイッチを表示しません。「設定」→「表示」でオン・オフし、回線名、余白、更新ボタンを確認します。「ウィジェットを編集」で「表示」「非表示」を選んだものはアプリの設定変更に追従せず、「アプリ設定を使用」に戻すと追従することを確認します。
- 高速通信の切り替えは、ホームの各回線、ホーム画面の各サイズ、ロック画面の専用ウィジェット、iOS 18以降のコントロールセンターで個別に確認します。アプリ内のプレビューだけではなく、ホーム画面やコントロールセンターに配置し、スイッチの表示と操作後の状態を確認します。実回線で試す場合は事前の設定を記録し、確認後に元に戻して再取得します。
- モックで切替制限と通信エラーを分けて確認します。前者はアプリの1分待ちのアラートとウィジェットのカウントダウン、後者は「再取得」を押してもアプリが開かず、切り替えが再送されないことを確認します。
- 開発版のウィジェットでは、複数回線の棒グラフの目盛りがそろうことと、契約容量が不明な回線で割合やリングが表示されないことを確認します。
- 横長と大のウィジェットでは、残量と今日の使用量、または今日の使用量と日別グラフの取得時刻が異なるときに時刻を分けて表示します。複数回線では項目ごとに最も古い時刻を表示します。
- 手動更新中の砂時計と「更新中」の表示を確認します。更新が中断されても開始から2分で更新中の扱いを終えます。画面に反映する時刻はiOSが決めます。
- 実アカウントの認証と取得結果、App GroupとKeychainの共有、実機でのウィジェットの自動更新や通知は、ビルドやテストの結果とは分けて記録します。

実通信だけを確認するには `swift run --package-path Tools/IIJFetcher IIJFetcher` を使います。IDとパスワードはコマンド引数にせず、標準入力から渡してください。[IIJFetcherの使い方](../Tools/IIJFetcher/README.md)に手順があります。

## データの扱い

- アプリとウィジェットの共有処理は `Shared/` にあります。Swiftパッケージの共有ファイルは相対シンボリックリンクです。コピーを作らず、リンク先のソースを編集してください。
- アプリのキャッシュは `gapi.payload.v2`、ウィジェットのキャッシュは `gapi.widget.snapshot.v2` です。先頭回線だけを保存した従来のv2スナップショットも読み込めます。更新後は回線IDごとに残量と利用量を保存します。
- ショートカットの「データを取得」はJSONテキストを返します。「入力から辞書を取得」で `top.serviceInfoList`（残量・容量はGB）、`dailyUsage`（MB）、`monthlyUsage`（GB）、`bill` などを参照できます。取得日時はISO 8601形式です。`thirtyDayUsage` は保存済みの履歴だけを含みます。
- ログイン情報や認証トークン、実際の通信結果をリポジトリに含めないでください。デバッグ画面、ログ、ショートカットの出力を共有する前に、電話番号や契約・請求情報が含まれていないか確認してください。

更新や保存の仕組みは[プロジェクト構造](PROJECT-STRUCTURE.md)を参照してください。エンドポイントや応答形式を変えるときは、共有モデルと変換処理を更新します。CLIとテスト、[API資料](iij_endpoints.md)にも同じ変更を反映します。

## GitHub Actionsと配布

[PR用](../.github/workflows/pr-firebase-distribution.yml)と[mainへのプッシュ用](../.github/workflows/release-testflight.yml)のワークフローはDiscord通知専用です。ドラフトPRは通知対象外です。どちらも手動で実行できます。

通知には `DISCORD_WEBHOOK_URL`、GitHub APIの参照には `GITHUB_TOKEN` を使います。ビルド、テスト、Firebase App DistributionやTestFlightへの配布は行いません。アプリとウィジェットはFirebase SDKを使わないため、`GoogleService-Info.plist` は不要です。
