import Foundation

/// GAPI の Authorization に付ける My IIJmio 公式アプリのバージョン。
/// 設定で上書きした値は App Group に保存し、アプリとウィジェットの次回ログインから使う。
enum GAPIAppVersion {
    nonisolated static let defaultValue = "3.3.2"
    private static let store = DefaultsStore<String>("gapi.appVersion.v1")

    static var current: String { savedOverride ?? defaultValue }

    /// 設定で上書きしたバージョン。不正な保存値は無視して既定値を使う。
    static var savedOverride: String? { store.load().flatMap(validated) }

    static func saveOverride(_ version: String?) {
        if let version = override(for: version) { store.save(version) } else { store.clear() }
    }

    /// 既定値と同じ値は保存せず、アプリ更新で既定値が変わったときに追従させる。
    nonisolated static func override(for text: String?) -> String? {
        guard let version = text.flatMap(validated), version != defaultValue else { return nil }
        return version
    }

    /// ヘッダーの区切り文字を混入させないよう、数字をピリオドで区切った形式だけを受け付ける。
    nonisolated static func validated(_ text: String) -> String? {
        let version = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard version.count <= 32, version.wholeMatch(of: #/[0-9]+(?:\.[0-9]+){0,3}/#) != nil else { return nil }
        return version
    }
}

/// App Store の公開情報から My IIJmio 公式アプリの最新バージョンを調べる。認証情報は送らない。
struct MyIIJmioAppStoreLookup {
    struct Release: Equatable {
        let version: String
        let releasedAt: Date?
    }

    static let appID = "1574157265"
    static let bundleID = "jp.ad.iij.my-iijmio"

    static let shared: Self = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 20
        return Self(session: URLSession(configuration: config))
    }()

    let session: URLSession

    func latestRelease() async throws -> Release {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")
        components?.queryItems = [URLQueryItem(name: "id", value: Self.appID), URLQueryItem(name: "country", value: "jp")]
        guard let url = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try Self.decodeRelease(data)
    }

    /// 別アプリの結果を誤って採用しないよう、bundle ID が一致する結果だけを読む。
    static func decodeRelease(_ data: Data) throws -> Release {
        struct Lookup: Decodable {
            struct Result: Decodable { let bundleId, version, currentVersionReleaseDate: String? }
            let results: [Result]
        }
        let results = try JSONDecoder().decode(Lookup.self, from: data).results
        guard let app = results.first(where: { $0.bundleId == bundleID }),
              let version = app.version.flatMap(GAPIAppVersion.validated) else { throw URLError(.cannotParseResponse) }
        let releasedAt = app.currentVersionReleaseDate.flatMap { ISO8601DateFormatter().date(from: $0) }
        return Release(version: version, releasedAt: releasedAt)
    }
}
