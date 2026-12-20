import Foundation

final class GAPIHTTPClient {
    private let session: URLSession
    private let debugStore: DebugResponseStore?

    init(debugResponsesEnabled: Bool, session: URLSession? = nil) {
        debugStore = debugResponsesEnabled ? .shared : nil
        self.session = session ?? Self.makeSession()
    }

    private static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 60
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }

    func get<Response: Decodable>(path: String, authorization: String, query: [URLQueryItem] = [],
                                  forceUpdate: Bool = false) async throws -> Response {
        try await request(path: path, method: "GET", authorization: authorization, query: query, forceUpdate: forceUpdate)
    }

    func request<Response: Decodable>(path: String, method: String, authorization: String,
                                      query: [URLQueryItem] = [], forceUpdate: Bool = false,
                                      body: (any Encodable)? = nil) async throws -> Response {
        guard let base = URL(string: "https://gapi.iijmio.jp") else { throw MyIIJmioAPIError.invalidURL(path) }
        var url = base.appendingPathComponent(path)
        let items = query.filter { $0.value?.isEmpty == false }
        if !items.isEmpty { url.append(queryItems: items) }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        request.httpMethod = method
        request.allHTTPHeaderFields = [
            "Accept": "application/json", "Content-Type": "application/json", "charset": "utf-8",
            "Cache-Control": "no-store", "Authorization": authorization, "timeout": "45000"
        ]
        if forceUpdate { request.setValue("1", forHTTPHeaderField: "ForceUpdate") }
        if let body { request.httpBody = try JSONEncoder().encode(body) }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MyIIJmioAPIError.invalidResponse }
        func record(_ title: String, pretty: Bool = false) {
            guard path != "/token", path != "/frontToken" else { return }
            debugStore?.appendResponse(title: title, path: path, category: .api,
                                       rawText: DebugPrettyFormatter.utf8String(from: data),
                                       formattedText: pretty ? DebugPrettyFormatter.prettyJSON(from: data) : nil)
        }
        record("GAPI \(http.statusCode)", pretty: true)
        switch http.statusCode {
        case 200..<300: break
        case 401, 403: throw MyIIJmioAPIError.invalidSession
        case 505: throw MyIIJmioAPIError.forcedUpdate
        default: throw MyIIJmioAPIError.httpError(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            record("GAPI decode failure")
            throw error
        }
    }
}
