# IIJmio の GAPI と会員サイト

MioWidget のログイン先は GAPI のみ。通常の更新は GAPI で完結する。
手動で30日表や会員サイトの請求を取得するときは、GAPI の一時トークンでシングルサインオンする。

## GAPI

ベース URL：`https://gapi.iijmio.jp`

### 認証

`POST /token` に `Authorization: appVersion=3.3.2` を付け、次の JSON を送る。

```json
{
  "loginId": "<mioID またはメールアドレス>",
  "password": "<パスワード>"
}
```

ログインに成功すると `mioId` と `token` が返る。`contractorName` は省略される場合がある。認証が必要なリクエストには次のヘッダーを付ける。

```http
Authorization: Bearer <token>,appVersion=3.3.2
Accept: application/json
Content-Type: application/json
Cache-Control: no-store
```

MioWidget は保存済みのトークンを使い、HTTP 401・403 で再ログインする。HTTP 505 はアプリの更新要求を示す。

`appVersion` の既定値は `GAPIAppVersion.defaultValue`（現在は `3.3.2`）。設定の「アプリバージョン」で上書きでき、App Store の公開情報（`GET https://itunes.apple.com/lookup?id=1574157265&country=jp` の結果のうち、`bundleId` が `jp.ad.iij.my-iijmio` のものの `version`）から最新版を取得して設定することもできる。保存済みトークンの発行時と設定のバージョンが異なる場合は、次の更新時に保存済みの資格情報で再ログインする。

### 通常の更新で使う API

| リクエスト | 取得内容 | 主な応答フィールド |
| --- | --- | --- |
| `GET /lineInfo` | 回線一覧 | `lineInfo.hdcList[]`、`lineInfo.hddList[]` 内の `serviceCode`、`lineServiceCode`、`planName`、`telNo` |
| `GET /dataTraffic` | 残量、当月の利用量、高速通信の状態、直近7日分の日別利用量 | 各回線の `thisMonthDataList`、`lastSevenDaysDataList` |
| `GET /pastDataTraffic` | 回線ごとの過去5か月分の月別利用量と当月の日別利用量 | `lastFiveMonthInfo[]`、`thisMonthInfo`、`thisMonthDailyInfo[]` |
| `GET /contract` | 契約プラン、利用開始日、契約状態 | `contract.hdcList[]`、`contract.hddList[]` |
| `GET /usageFee` | 請求月、合計額、明細 | `billingMonth`、`billingTotalAmount`、`billingSummary[]`、`detailDataList[].detailItemList[]` |

`/dataTraffic` の `dataDetailFlag` は概要が `0`、詳細が `1`。回線の指定には `serviceCode`、`lineServiceCode`、`mainLineServiceCode` を使う。
MioWidget は `dataDetailFlag=1` を指定し、`/lineInfo` の先頭回線の `lineServiceCode` を `mainLineServiceCode` に渡す。

`thisMonthDataList` の `availableDataTraffic` は残量、`maxDataTraffic` は容量を示す。
`lastSevenDaysDataList` は応答に含まれない場合がある。含まれる場合は `dailyDataList[]` の `high` と `low` がそれぞれ高速・低速の利用量を示す。

`/pastDataTraffic` には `serviceCode` を渡す。コードが `hdc` で始まる場合は `lineServiceCode` を省略し、それ以外は回線コードも渡す。

手動更新時は `/lineInfo`、`/dataTraffic`、`/pastDataTraffic` に `ForceUpdate: 1` を付ける。

### 高速通信の切り替え

`/dataTraffic` の `thisMonthDataList.couponStatus` が `1` ならオン、`0` ならオフ。状態や回線コードが不明な場合は切り替えない。

`POST /couponStatus` に対象回線の `serviceCode`、`lineServiceCode` と変更後の `couponStatus`（数値）を JSON で送る。
応答の `statusCode`、`mioId`、両コードと設定値を照合する。短時間に続けて切り替えると HTTP 429 が返る場合がある。クライアントは JSON の `statusCode` が 429 の場合も同じ切替制限として扱い、1分以上待つよう案内する。タイマーによる再送はしない。

「使いすぎアラート」と「高速通信の自動オフ」がともにオンの場合、通常のデータ更新時に当日の高速通信量が「日ごとの基準」以上の回線を同じ API でオフにする。切替制限中の回線は見送り、制限が解けた後のデータ更新時に再判定する。

### お知らせ

`GET /mio-announce/` は認証不要。末尾にスラッシュを付ける。
応答は `label`（見出し）、`url`（記事）、`publish_start`（日本時間の `yyyy/MM/dd HH:mm:ss`）を持つ JSON 配列。

## 会員サイトへのシングルサインオン

GAPI の `GET /frontToken` に Bearer 認証を付け、一時トークン `token` を取得する。
次の URL の `nextUrl` には30日表または請求一覧のパスを渡す。MioWidget は `serviceCode` を省略し、`webView=true` を指定する。

```text
https://www.iijmio.jp/mobileappauth/signOn?token=<一時トークン>&nextUrl=<遷移先>&serviceCode=<契約コード>&webView=<true|false>
```

リダイレクト先の GET 応答をそのまま使う。同じ操作に必要な POST にだけ、一時セッションの Cookie を使う。
Cookie は次回の取得に引き継がず、パスワードや GAPI の Bearer トークンを会員サイトに送らない。

### 30日表

「利用量」→「日別」のボタンを押したときだけ取得する。タブの表示や通常更新では取得しない。

| リクエスト | 処理 |
| --- | --- |
| `GET /service/setup/hdc/viewdailydata/` | HTML の各フォームから `hdoCode` と CSRF トークン `_csrf` を読み取る |
| `POST /service/setup/hdc/viewdailydata/` | フォームごとに `hdoCode` と `_csrf` を `application/x-www-form-urlencoded` で送り、日別利用量の表を取得する |

利用量には GET のプレビュー値を使わず、POST で取得した表を使う。
GAPI の `lineServiceCode` と照合して回線を特定し、同じ日付の高速通信量は GAPI の値を優先する。
低速通信量が GAPI にない日は、表の値で補う。

### 請求一覧・明細

「請求」の「通常」は GAPI の `/usageFee` を使う。「会員サイト（長期）」では次の API を使う。

| リクエスト | 処理 |
| --- | --- |
| `GET /api/member/getBillSummary` | `billList[]` の `month`（年月）、`totalAmount`、`isUnpaid`、`billNoList[]` を読む |
| `POST /customer/bill/detail/` | 対象月の全請求番号を `billNoList=…&billNoList=…` の形式で送り、HTML から合計、税額、項目別の明細を読む |

明細を開くたびに新しいセッションで一覧を取得し、対象月と請求番号が一致した場合だけ POST する。

## MioWidget が使っていない API（GAPI）

| リクエスト | 用途 | パラメータ・応答 |
| --- | --- | --- |
| `DELETE /token` | ログアウト | 認証済みのトークンを使用 |
| `GET /identityStatus` | 契約者の状態とメンテナンス状況の確認 | 通常は `ForceUpdate: 1` を付ける。応答は `code`、`IdentityStatus[]` 内の `Contractor` と `DoryStatus` |
| `POST /detectReplace` | 応答の mioID が一致しない場合の通知 | `mioId`、`invalidMioId`、`api` を送信 |

旧会員サイトのログイン経路（`GET /auth/login/` → `POST /api/member/login` に `mioId` と `password` を送信）は使用しない。
