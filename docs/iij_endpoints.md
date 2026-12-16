# IIJmio の GAPI と Cookie API

MioWidget は通常の更新に GAPI を使い、過去30日分の利用量だけを会員サイトの Cookie API から取得する。
認証はそれぞれ独立しており、GAPI の取得に失敗しても Cookie API には切り替えない。

## GAPI

ベース URL：`https://gapi.iijmio.jp`

### 認証

`POST /token` に `Authorization: appVersion=3.2.5` を付け、次の JSON を送る。

```json
{
  "loginId": "<mioID またはメールアドレス>",
  "password": "<パスワード>"
}
```

ログインに成功すると `mioId` と `token` が返る。`contractorName` は省略される場合がある。認証が必要なリクエストには次のヘッダーを付ける。

```http
Authorization: Bearer <token>,appVersion=3.2.5
Accept: application/json
Content-Type: application/json
Cache-Control: no-store
```

MioWidget は保存済みのトークンを使い、HTTP 401・403 で再ログインする。HTTP 505 はアプリの更新要求を示す。

### MioWidget が使う取得 API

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

### MioWidget が使っていない API

| リクエスト | 用途 | パラメータ・応答 |
| --- | --- | --- |
| `DELETE /token` | ログアウト | 認証済みのトークンを使用 |
| `GET /identityStatus` | 契約者の状態とメンテナンス状況の確認 | 通常は `ForceUpdate: 1` を付ける。応答は `code`、`IdentityStatus[]` 内の `Contractor` と `DoryStatus` |
| `POST /couponStatus` | 高速通信のオン・オフ | `serviceCode`、`lineServiceCode`、`couponStatus` を送信 |
| `POST /detectReplace` | 応答の mioID が一致しない場合の通知 | `mioId`、`invalidMioId`、`api` を送信 |
| `GET /frontToken` | 会員サイトへのシングルサインオン | Bearer 認証で一時トークン `token` を取得 |
| `GET /mio-announce` | お知らせの取得 | 認証不要。応答は JSON |

シングルサインオンでは`/frontToken` で取得した一時トークンを次の URL に渡す。`serviceCode` は省略できる。

```text
https://www.iijmio.jp/mobileappauth/signOn?token=<一時トークン>&nextUrl=<遷移先>&serviceCode=<契約コード>&webView=<true|false>
```

## Cookie API（会員サイト）

ベース URL：`https://www.iijmio.jp`

MioWidget は利用量タブを開くたびに、保存済みの Cookie で30日分の利用量を取得する。
Cookie が失効した場合は会員サイトに再ログインする。

| リクエスト | 処理 |
| --- | --- |
| `GET /auth/login/` | ログインページを開く |
| `POST /api/member/login` | `mioId` と `password` を JSON で送ってログインする |
| `GET /service/setup/hdc/viewdailydata/` | HTML の各フォームから `hdoCode` と CSRF トークン `_csrf` を読み取る |
| `POST /service/setup/hdc/viewdailydata/` | フォームごとに `hdoCode` と `_csrf` を `application/x-www-form-urlencoded` で送り、日別利用量の表を取得する |

利用量には GET のプレビュー値を使わず、POST で取得した表を使う。
GAPI の `lineServiceCode` と照合して回線を特定し、同じ日付の高速通信量は GAPI の値を優先する。
低速通信量が GAPI にない日は、表の値で補う。
