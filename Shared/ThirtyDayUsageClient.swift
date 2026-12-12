import Foundation

enum ThirtyDayUsageError: LocalizedError {
    case invalidCredentials, invalidSession, invalidURL(String), invalidResponse, httpError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidCredentials: "資格情報が設定されていません"
        case .invalidSession: "有効なセッションが見つかりませんでした"
        case .invalidURL(let path): "無効なURL: \(path)"
        case .invalidResponse: "サーバーレスポンスを解釈できませんでした"
        case .httpError(let code): "HTTPステータス \(code) で失敗しました"
        }
    }
}

/// 会員サイトは30日表だけに使用する。GAPIの代替取得経路は持たない。
final class ThirtyDayUsageClient {
    private struct APIErrorEnvelope: Decodable { let error: String? }
    private let dailyPath = "/service/setup/hdc/viewdailydata/"
    private let loginPath = "/api/member/login"
    private let session: URLSession
    private let debugStore: DebugResponseStore?
    private var activeCredentials: Credentials?

    init(debugResponsesEnabled: Bool = true, session: URLSession? = nil) {
        debugStore = debugResponsesEnabled ? .shared : nil
        if let session {
            self.session = session
            return
        }
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = true
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.httpMaximumConnectionsPerHost = 12
        if debugResponsesEnabled {
            config.httpCookieStorage = .sharedCookieStorage(forGroupContainerIdentifier: AppGroup.identifier)
        }
        config.sharedContainerIdentifier = AppGroup.identifier
        config.httpAdditionalHeaders = ["Accept": "application/json", "User-Agent": "IIJFetcher/1.0"]
        self.session = URLSession(configuration: config)
    }

    func clearPersistedSession() {
        activeCredentials = nil
        guard let storage = session.configuration.httpCookieStorage else { return }
        storage.cookies?.forEach(storage.deleteCookie)
    }

    func isAuthenticationError(_ error: Error) -> Bool {
        if case ThirtyDayUsageError.invalidSession = error { return true }
        if case ThirtyDayUsageError.httpError(let code) = error { return [401, 403, 419].contains(code) }
        let apiError = error as NSError
        guard apiError.domain == "IIJAPI" else { return false }
        let message = apiError.localizedDescription
        let lower = message.lowercased()
        return lower.contains("login") || lower.contains("unauthorized") || message.contains("ログイン")
            || message.contains("ERROR_CODE_032") || message.contains("ERROR_CODE_023")
    }

    /// 既存セッションを優先し、認証エラーの場合だけログインを試す。
    func fetchThirtyDays(retryingWith credentials: Credentials?) async throws -> [DailyUsageService] {
        do { return try await fetchDailyUsage() }
        catch where isAuthenticationError(error) {
            guard let credentials else { throw WidgetRefreshError.missingCredentials }
            return try await fetchThirtyDays(credentials: credentials)
        }
    }

    func fetchThirtyDays(credentials: Credentials? = nil) async throws -> [DailyUsageService] {
        guard let credentials else { return try await fetchDailyUsage() }
        guard credentials.isComplete else { throw ThirtyDayUsageError.invalidCredentials }
        if activeCredentials != credentials { try await login(credentials) }
        do {
            return try await fetchDailyUsage()
        } catch where isAuthenticationError(error) {
            try await login(credentials)
            return try await fetchDailyUsage()
        }
    }

    private func login(_ credentials: Credentials) async throws {
        activeCredentials = nil
        _ = try await request("/auth/login/")
        _ = try await request(loginPath, body: JSONEncoder().encode(credentials))
        try Task.checkCancellation()
        activeCredentials = credentials
    }

    private func fetchDailyUsage() async throws -> [DailyUsageService] {
        let data = try await request(dailyPath)
        let html = String(data: data, encoding: .utf8)
        debugStore?.appendResponse(title: "日次利用量 ランディング", path: "\(dailyPath) [GET]",
                                   category: .scraping, rawText: html ?? data.base64EncodedString())
        guard let html else { throw ThirtyDayUsageError.invalidResponse }
        let forms = DataUsageHTMLParser(html: html).extractLandingPageForms().forms
        guard !forms.isEmpty else { throw ThirtyDayUsageError.invalidResponse }
        var services: [DailyUsageService] = []
        for form in forms {
            do {
                let detail = try await request(dailyPath, body: formBody(form))
                guard let text = String(data: detail, encoding: .utf8),
                      let service = DataUsageHTMLParser(html: text).parseDailyService(hdoCode: form.hdoCode),
                      !service.entries.isEmpty else { throw ThirtyDayUsageError.invalidResponse }
                debugStore?.appendResponse(title: "日次利用量 詳細 \(form.hdoCode)", path: "\(dailyPath) [POST]",
                                           category: .scraping, rawText: text,
                                           formattedText: DebugPrettyFormatter.prettyJSONString(service))
                services.append(service)
            } catch {
                debugStore?.appendResponse(title: "日次利用量 詳細 (取得失敗) \(form.hdoCode)", path: "\(dailyPath) [POST]",
                                           category: .scraping, rawText: error.localizedDescription)
                throw error
            }
        }
        return services
    }

    private func formBody(_ form: DataUsageFormDescriptor) throws -> Data {
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "hdoCode", value: form.hdoCode),
            URLQueryItem(name: "_csrf", value: form.csrfToken)
        ]
        guard let query = components.percentEncodedQuery else { throw ThirtyDayUsageError.invalidResponse }
        return Data(query.replacingOccurrences(of: "+", with: "%2B").utf8)
    }

    private func request(_ path: String, body: Data? = nil) async throws -> Data {
        guard let url = URL(string: "https://www.iijmio.jp\(path)") else { throw ThirtyDayUsageError.invalidURL(path) }
        var request = URLRequest(url: url, timeoutInterval: 30)
        let method = body == nil ? "GET" : "POST"
        request.httpMethod = method
        if let body {
            request.httpBody = body
            let type = path == loginPath ? "application/json" : "application/x-www-form-urlencoded"
            request.setValue(type, forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ThirtyDayUsageError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            debugStore?.appendResponse(title: "HTTP \(http.statusCode) \(method)", path: path,
                                       category: path == loginPath ? .api : .scraping,
                                       rawText: DebugPrettyFormatter.utf8String(from: data))
            throw ThirtyDayUsageError.httpError(http.statusCode)
        }
        if path == dailyPath, http.url?.path.contains("login") == true { throw ThirtyDayUsageError.invalidSession }
        if let code = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data).error {
            let message = switch (path == loginPath, code) {
            case (true, "WARNING_CODE_008"), (true, "ERROR_CODE_008"): "ユーザー名またはパスワードが間違っています"
            case (true, _): "ログインエラー: \(code)"
            case (false, _): "APIエラー: \(code)"
            }
            throw NSError(domain: "IIJAPI", code: 0, userInfo: [NSLocalizedDescriptionKey: message])
        }
        return data
    }
}
