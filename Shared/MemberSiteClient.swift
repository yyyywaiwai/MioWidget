import Foundation

enum MemberSiteError: LocalizedError {
    case invalidSession, invalidResponse, httpError(Int), connectionFailed

    var errorDescription: String? {
        switch self {
        case .invalidSession: "会員サイトのセッションが無効です。もう一度取得してください。"
        case .invalidResponse: "会員サイトのデータを読み取れませんでした。"
        case .httpError(let code): "会員サイトからの取得に失敗しました（HTTP \(code)）。"
        case .connectionFailed: "会員サイトに接続できませんでした。"
        }
    }
}

/// 1回の取得にだけ使うセッション。SSO のリダイレクト先の応答がそのまま最初の GET になる。
final class MemberSiteClient {
    private let dailyPath = "/service/setup/hdc/viewdailydata/"
    private let summaryPath = "/api/member/getBillSummary"
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
            return
        }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)
    }

    func fetchThirtyDays(frontToken: String) async throws -> [DailyUsageService] {
        let data = try await signOn(frontToken, next: dailyPath)
        guard let html = String(data: data, encoding: .utf8) else { throw MemberSiteError.invalidResponse }
        let forms = DataUsageHTMLParser(html: html).extractLandingPageForms().forms
        guard !forms.isEmpty else { throw MemberSiteError.invalidResponse }
        var services: [DailyUsageService] = []
        for form in forms {
            let detail = try await post(dailyPath, fields: [
                URLQueryItem(name: "hdoCode", value: form.hdoCode),
                URLQueryItem(name: "_csrf", value: form.csrfToken)
            ])
            guard let text = String(data: detail, encoding: .utf8),
                  let service = DataUsageHTMLParser(html: text).parseDailyService(hdoCode: form.hdoCode),
                  !service.entries.isEmpty else { throw MemberSiteError.invalidResponse }
            services.append(service)
        }
        return services
    }

    func fetchBillSummary(frontToken: String) async throws -> BillSummaryResponse {
        try await WebBilling.summary(from: signOn(frontToken, next: summaryPath))
    }

    func fetchBillDetail(frontToken: String, entry: BillSummaryResponse.BillEntry) async throws -> BillDetailResponse {
        // 古い画面を開いたままアカウントが変わった場合、別の契約の請求番号を送信しない。
        let current = try await fetchBillSummary(frontToken: frontToken)
        guard let numbers = entry.billNoList, !numbers.isEmpty,
              current.billList.contains(where: { $0.month == entry.month && $0.billNoList == numbers }) else {
            throw MemberSiteError.invalidSession
        }
        let data = try await post("/customer/bill/detail/", fields: numbers.map {
            URLQueryItem(name: "billNoList", value: $0)
        })
        return try WebBilling.detail(from: data)
    }

    private func signOn(_ token: String, next path: String) async throws -> Data {
        guard !token.isEmpty,
              var url = URLComponents(string: "https://www.iijmio.jp/mobileappauth/signOn") else {
            throw MemberSiteError.invalidSession
        }
        url.percentEncodedQuery = try encode([
            URLQueryItem(name: "token", value: token),
            URLQueryItem(name: "nextUrl", value: path),
            URLQueryItem(name: "webView", value: "true")
        ])
        guard let endpoint = url.url else { throw MemberSiteError.invalidResponse }
        return try await perform(URLRequest(url: endpoint), expecting: path)
    }

    private func post(_ path: String, fields: [URLQueryItem]) async throws -> Data {
        guard let endpoint = URL(string: "https://www.iijmio.jp\(path)") else { throw MemberSiteError.invalidResponse }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = try Data(encode(fields).utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        return try await perform(request, expecting: path)
    }

    private func encode(_ fields: [URLQueryItem]) throws -> String {
        var components = URLComponents()
        components.queryItems = fields
        guard let query = components.percentEncodedQuery else { throw MemberSiteError.invalidResponse }
        return query.replacingOccurrences(of: "+", with: "%2B")
    }

    private func perform(_ request: URLRequest, expecting path: String) async throws -> Data {
        try Task.checkCancellation()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request, delegate: MemberSiteRedirect(path: path))
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            // URL エラーの userInfo に一時トークンを含む URL が入る場合がある。
            throw MemberSiteError.connectionFailed
        }
        guard let http = response as? HTTPURLResponse else { throw MemberSiteError.invalidResponse }
        switch http.statusCode {
        case 200..<300: break
        case 300..<400, 401, 403, 419: throw MemberSiteError.invalidSession
        default: throw MemberSiteError.httpError(http.statusCode)
        }
        guard MemberSiteRedirect.matches(http.url, path: path) else { throw MemberSiteError.invalidSession }
        return data
    }
}

private final class MemberSiteRedirect: NSObject, URLSessionTaskDelegate {
    private let path: String

    init(path: String) { self.path = path }

    nonisolated static func matches(_ url: URL?, path: String) -> Bool {
        guard let url, url.scheme == "https", url.host == "www.iijmio.jp", (url.port ?? 443) == 443 else { return false }
        return url.path == path || url.path + "/" == path
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask,
                                willPerformHTTPRedirection response: HTTPURLResponse,
                                newRequest request: URLRequest,
                                completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        guard Self.matches(request.url, path: path) else {
            completionHandler(nil)
            return
        }
        var next = request
        next.setValue(nil, forHTTPHeaderField: "Referer")
        completionHandler(next)
    }
}
