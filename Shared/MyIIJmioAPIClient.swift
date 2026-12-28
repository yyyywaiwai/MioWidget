import Foundation

enum MyIIJmioAPIError: LocalizedError {
    case invalidCredentials, invalidSession, invalidURL(String), invalidResponse, forcedUpdate, httpError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidCredentials: "MyIIJmio GAPI の資格情報が設定されていません"
        case .invalidSession: "MyIIJmio GAPI の認証セッションが無効です"
        case .invalidURL(let path): "MyIIJmio GAPI のURLが無効です: \(path)"
        case .invalidResponse: "MyIIJmio GAPI のレスポンスを解釈できませんでした"
        case .forcedUpdate: "MyIIJmio GAPI が公式アプリの更新を要求しています。設定の「アプリバージョン」で最新のバージョンを設定してください"
        case .httpError(let code): "MyIIJmio GAPI がHTTP \(code)を返しました"
        }
    }
}

final class MyIIJmioAPIClient {
    private let http: GAPIHTTPClient
    private let persistSession: Bool
    private let fixedAppVersion: String?

    /// 設定の変更を次回ログインから反映するため、生成時ではなくログイン時に読む。
    var appVersion: String { fixedAppVersion ?? GAPIAppVersion.current }

    init(debugResponsesEnabled: Bool = true, persistSession: Bool = true, session: URLSession? = nil,
         appVersion: String? = nil) {
        http = GAPIHTTPClient(debugResponsesEnabled: debugResponsesEnabled, session: session)
        self.persistSession = persistSession
        fixedAppVersion = appVersion
    }

    func clearPersistedSession() { try? AppGroup.session.delete() }

    func isAuthenticationError(_ error: Error) -> Bool {
        switch error {
        case MyIIJmioAPIError.invalidSession, MyIIJmioAPIError.httpError(401), MyIIJmioAPIError.httpError(403): true
        default: false
        }
    }

    func session(for credentials: Credentials?) async throws -> MyIIJmioSession {
        let version = appVersion
        guard let credentials else {
            guard let stored = try AppGroup.session.load(), !stored.token.isEmpty else { throw MyIIJmioAPIError.invalidSession }
            // バージョンを変更した後は、保存済みの資格情報で再ログインさせる。
            guard stored.appVersion == version else {
                clearPersistedSession()
                throw MyIIJmioAPIError.invalidSession
            }
            return stored
        }
        guard credentials.isComplete else { throw MyIIJmioAPIError.invalidCredentials }
        let body = ["loginId": credentials.mioId, "password": credentials.password]
        let response: GAPILoginResponse = try await http.request(
            path: "/token", method: "POST", authorization: "appVersion=\(version)", body: body
        )
        guard !response.token.isEmpty, !response.mioId.isEmpty else { throw MyIIJmioAPIError.invalidResponse }
        let session = MyIIJmioSession(token: response.token, mioId: response.mioId, contractorName: response.contractorName,
                                      appVersion: version, createdAt: Date())
        if persistSession {
            try Task.checkCancellation()
            try AppGroup.session.save(session)
        }
        return session
    }

    func frontToken(session: MyIIJmioSession) async throws -> String {
        let response: GAPIFrontTokenResponse = try await get("/frontToken", session)
        guard !response.token.isEmpty, response.mioId == nil || response.mioId == session.mioId else {
            throw MyIIJmioAPIError.invalidResponse
        }
        return response.token
    }

    func setHighSpeed(enabled: Bool, line: TrafficSummary.ServiceInfo, session: MyIIJmioSession) async throws {
        struct Change: Encodable {
            let serviceCode, lineServiceCode: String
            let couponStatus: Int
        }
        guard let code = line.serviceCode, !code.isEmpty, !line.id.isEmpty, line.highSpeedEnabled != nil else {
            throw HighSpeedError.unavailable
        }
        let change = Change(serviceCode: code, lineServiceCode: line.id, couponStatus: enabled ? 1 : 0)
        try Task.checkCancellation()
        let result: GAPICouponResponse
        do {
            result = try await http.request(path: "/couponStatus", method: "POST",
                                            authorization: authorization(session), body: change)
        } catch MyIIJmioAPIError.httpError(429) {
            throw HighSpeedError.tooFrequent
        }
        if result.statusCode == 429 { throw HighSpeedError.tooFrequent }
        guard result.statusCode == 200, result.mioId == session.mioId, result.serviceCode == code,
              result.lineServiceCode == line.id, result.couponStatus == change.couponStatus else {
            throw HighSpeedError.unconfirmed
        }
    }

    func fetchAll(credentials: Credentials?, forceUpdate: Bool = false) async throws -> AggregatePayload {
        try await fetchAll(session: session(for: credentials), forceUpdate: forceUpdate)
    }

    func fetchAll(session: MyIIJmioSession, forceUpdate: Bool = false) async throws -> AggregatePayload {
        let (lines, traffic) = try await fetchTraffic(session, forceUpdate: forceUpdate)
        let contract: GAPIContractResponse = try await get("/contract", session)
        let fee: GAPIUsageFeeResponse = try await get("/usageFee", session)
        var history: [GAPIPastTrafficResult] = []
        for line in traffic.dataTraffic.resolvedLines {
            guard let code = line.serviceCode, !code.isEmpty else { continue }
            let lineCode = code.lowercased().hasPrefix("hdc") ? nil : line.lineServiceCode
            let query = [URLQueryItem(name: "serviceCode", value: code), URLQueryItem(name: "lineServiceCode", value: lineCode)]
            history.append(.init(line: line, response: try await get(
                "/pastDataTraffic", session, query: query, forceUpdate: forceUpdate
            )))
        }
        return MyIIJmioPayloadMapper.aggregatePayload(lineInfo: lines, dataTraffic: traffic, contract: contract,
                                                       usageFee: fee, pastTraffic: history)
    }

    func fetchTop(credentials: Credentials?, forceUpdate: Bool = false) async throws
        -> (top: TrafficSummary, dailyUsage: [DailyUsageService]) {
        try await fetchTop(session: session(for: credentials), forceUpdate: forceUpdate)
    }

    func fetchTop(session: MyIIJmioSession, forceUpdate: Bool) async throws
        -> (top: TrafficSummary, dailyUsage: [DailyUsageService]) {
        let (_, traffic) = try await fetchTraffic(session, forceUpdate: forceUpdate)
        let recent = MyIIJmioPayloadMapper.mergeRecentUsage([], dataTraffic: traffic)
        return (MyIIJmioPayloadMapper.top(dataTraffic: traffic), recent)
    }

    func fetchBillDetail(entry: BillSummaryResponse.BillEntry, credentials: Credentials?) async throws -> BillDetailResponse {
        let fee: GAPIUsageFeeResponse = try await get("/usageFee", session(for: credentials))
        guard let detail = MyIIJmioPayloadMapper.billDetail(entry: entry, usageFee: fee)
        else { throw MyIIJmioAPIError.invalidResponse }
        return detail
    }

    private func fetchTraffic(_ session: MyIIJmioSession, forceUpdate: Bool) async throws
        -> (GAPILineInfoResponse, GAPIDataTrafficResponse) {
        let lines: GAPILineInfoResponse = try await get("/lineInfo", session, forceUpdate: forceUpdate)
        let query = [
            URLQueryItem(name: "dataDetailFlag", value: "1"),
            URLQueryItem(name: "mainLineServiceCode", value: lines.lineInfo.allLines.first?.lineServiceCode)
        ]
        return (lines, try await get("/dataTraffic", session, query: query, forceUpdate: forceUpdate))
    }

    private func get<Response: Decodable>(_ path: String, _ session: MyIIJmioSession, query: [URLQueryItem] = [],
                                           forceUpdate: Bool = false) async throws -> Response {
        try await http.get(path: path, authorization: authorization(session), query: query, forceUpdate: forceUpdate)
    }

    /// トークンは発行時のバージョンと組で送る。
    private func authorization(_ session: MyIIJmioSession) -> String {
        "Bearer \(session.token),appVersion=\(session.appVersion)"
    }
}

enum HighSpeedError: LocalizedError {
    case unavailable, unconfirmed, tooFrequent, updating

    static let alertTitle = "高速データ通信切替エラー"

    static func message(for error: Error) -> String {
        switch error {
        case WidgetRefreshError.missingCredentials, MyIIJmioAPIError.invalidCredentials, MyIIJmioAPIError.invalidSession:
            "ログイン情報を確認し、もう一度ログインしてください。"
        case is URLError:
            "通信環境を確認し、高速通信の状態を再取得してください。"
        case is DecodingError:
            HighSpeedError.unconfirmed.localizedDescription
        default:
            error.localizedDescription
        }
    }

    var errorDescription: String? {
        switch self {
        case .unavailable: "この回線では高速通信を切り替えられません。最新の情報を取得してください。"
        case .unconfirmed: "変更結果を確認できませんでした。最新の情報を取得してください。"
        case .tooFrequent: "1分以上時間を空けてから再度お試しください。"
        case .updating: "ウィジェットで更新中です。更新が終わってからもう一度お試しください。"
        }
    }
}
