import Foundation

struct MioAnnouncement: Codable, Equatable, Identifiable {
    let title: String
    let publishedAt: Date
    let url: URL?
    var id: String { url?.absoluteString ?? title }

    static let archiveURL = URL(string: "https://www.iijmio.jp/info/iij/")

    static func isOfficialURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.lowercased() == "www.iijmio.jp"
            && url.user == nil && url.password == nil && url.port == nil
            && url.standardized.path.hasPrefix("/info/")
    }

    func dateLabel(short: Bool) -> String {
        let calendar = UsageDateLabel.calendar
        let month = calendar.component(.month, from: publishedAt)
        let day = calendar.component(.day, from: publishedAt)
        return short ? "\(month)/\(day)" : "\(calendar.component(.year, from: publishedAt))年\(month)月\(day)日"
    }

    /// 見出し先頭の「【更新】」などを本文から分け、一覧ではタグとして表示する。
    var headline: (tags: [String], text: String) {
        var text = Substring(title)
        var tags: [String] = []
        while text.first == "【", let end = text.firstIndex(of: "】") {
            let tag = text[text.index(after: text.startIndex)..<end].trimmingCharacters(in: .whitespaces)
            let rest = text[text.index(after: end)...].drop(while: \.isWhitespace)
            guard !tag.isEmpty, !rest.isEmpty else { break }
            tags.append(tag)
            text = rest
        }
        return (tags, String(text))
    }

    /// 公開から3日以内を新着とする。端末の時計が遅れていても、未来の日時は新着に含める。
    func isNew(now: Date = Date()) -> Bool {
        publishedAt > now.addingTimeInterval(-3 * 86_400)
    }

    /// 日本時間で1週間以内なら「今日」「昨日」「n日前」を返す。
    func recentDateLabel(now: Date = Date()) -> String? {
        let calendar = UsageDateLabel.calendar
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: publishedAt),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ...0: return "今日"
        case 1: return "昨日"
        case 2...6: return "\(days)日前"
        default: return nil
        }
    }

    var weekdayLabel: String {
        let weekday = UsageDateLabel.calendar.component(.weekday, from: publishedAt)
        return ["日", "月", "火", "水", "木", "金", "土"][(weekday - 1) % 7]
    }

    /// 新しい順の一覧を、日本時間の年月ごとにまとめる。
    static func groupedByMonth(_ items: [Self]) -> [(title: String, items: [Self])] {
        let calendar = UsageDateLabel.calendar
        var groups: [(title: String, items: [Self])] = []
        for item in items {
            let parts = calendar.dateComponents([.year, .month], from: item.publishedAt)
            let title = "\(parts.year ?? 0)年\(parts.month ?? 0)月"
            if groups.last?.title == title {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append((title, [item]))
            }
        }
        return groups
    }

    static func decodeList(_ data: Data) throws -> [Self] {
        struct Row: Decodable {
            let label, url, publishStart: String?
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let rows = try decoder.decode([Row].self, from: data)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = UsageDateLabel.calendar.timeZone
        formatter.dateFormat = "yyyy/MM/dd HH:mm:ss"

        let items = rows.compactMap { row -> Self? in
            guard let title = row.label?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  let url = row.url.flatMap({ URL(string: $0) }), isOfficialURL(url),
                  let date = row.publishStart.flatMap(formatter.date(from:)) else { return nil }
            return Self(title: title, publishedAt: date, url: url)
        }
        // 明示的な空配列と、応答形式の変更で全件が読めなかった場合を区別する。
        guard rows.isEmpty || !items.isEmpty else { throw URLError(.cannotParseResponse) }
        var seen = Set<String>()
        return items.sorted { $0.publishedAt > $1.publishedAt }.filter { seen.insert($0.id).inserted }
    }
}

struct MioAnnouncementFeed: Codable, Equatable {
    let fetchedAt: Date
    let items: [MioAnnouncement]
    var nextRefresh: Date { fetchedAt.addingTimeInterval(30 * 60) }

    static var sample: Self {
        let now = Date()
        let titles = ["【更新】システムメンテナンスのお知らせ","動作確認端末を追加しました",
                      "ギガプランのキャンペーンについて", "サポート窓口の営業時間について",
                      "新しい端末の取り扱いを開始しました"]
        return Self(fetchedAt: now, items: titles.enumerated().map { index, title in
            MioAnnouncement(title: title, publishedAt: now.addingTimeInterval(-Double(index) * 86400), url: nil)
        })
    }
}

struct MioAnnouncementsClient {
    // 公開の配信データは回線情報・認証セッション・モックのいずれとも共有しない。
    static let shared: Self = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 15
        let store = DefaultsStore<MioAnnouncementFeed>("gapi.announcements.v1", sharedOnly: true)
        return Self(session: URLSession(configuration: config), readCache: store.load, saveCache: store.save)
    }()

    let session: URLSession
    let readCache: () -> MioAnnouncementFeed?
    let saveCache: (MioAnnouncementFeed) -> Void

    func load(isMock: Bool, force: Bool = false) async throws -> MioAnnouncementFeed {
        if isMock { return .sample }
        if !force, let cached = readCache(), (cached.fetchedAt..<cached.nextRefresh).contains(Date()) {
            return cached
        }
        guard let url = URL(string: "https://gapi.iijmio.jp/mio-announce/") else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let feed = try MioAnnouncementFeed(fetchedAt: Date(), items: MioAnnouncement.decodeList(data))
        try Task.checkCancellation()
        saveCache(feed)
        return feed
    }
}
