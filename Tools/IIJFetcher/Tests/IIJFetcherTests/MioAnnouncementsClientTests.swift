import Foundation
import XCTest
@testable import IIJFetcher

final class MioAnnouncementsClientTests: XCTestCase {
    func testFetch_AnonymousRequestAndNewestUniqueArticlesInJapanTime() async throws {
        let stub = try HTTPStub([.data(gapiFixture("mio-announce"))])
        var cache: MioAnnouncementFeed?
        let client = MioAnnouncementsClient(session: stub.session, readCache: { cache }, saveCache: { cache = $0 })
        let feed = try await client.load(isMock: false)
        XCTAssertEqual(stub.urls, ["https://gapi.iijmio.jp/mio-announce/"])
        let request = try XCTUnwrap(stub.requests.first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        XCTAssertFalse(request.httpShouldHandleCookies)
        XCTAssertEqual(feed.items.map(\.title), ["メンテナンスのお知らせ", "端末追加"])
        let first = try XCTUnwrap(feed.items.first)
        XCTAssertEqual(first.publishedAt, ISO8601DateFormatter().date(from: "2025-12-31T16:02:03Z"))
        XCTAssertEqual(first.dateLabel(short: false), "2026年1月1日")
        XCTAssertEqual(first.dateLabel(short: true), "1/1")
        XCTAssertEqual(cache, feed)
        let repeated = try await client.load(isMock: false)
        XCTAssertEqual(repeated, feed)
        XCTAssertEqual(stub.requests.count, 1)
    }

    func testFetch_ExpiredCacheAndManualRetryPreserveLastSuccessUntilValidEmptyFeed() async throws {
        let stub = HTTPStub([.http(503), .timeout, "bad JSON", #"[{"label":"invalid"}]"#, "[]"])
        let cached = MioAnnouncementFeed(fetchedAt: Date().addingTimeInterval(-1801), items: [.init(
            title: "前回分", publishedAt: Date(), url: MioAnnouncement.archiveURL
        )])
        var cache = cached
        let client = MioAnnouncementsClient(session: stub.session, readCache: { cache }, saveCache: { cache = $0 })
        for _ in 0..<4 {
            do {
                _ = try await client.load(isMock: false)
                XCTFail("Expected fetch failure")
            } catch {
                XCTAssertEqual(cache, cached)
            }
        }
        cache = MioAnnouncementFeed(fetchedAt: Date(), items: cached.items)
        let fresh = try await client.load(isMock: false, force: true)
        XCTAssertTrue(fresh.items.isEmpty)
        XCTAssertEqual(cache, fresh)
        XCTAssertEqual(stub.requests.count, 5)
    }

    func testMock_BypassesTransportAndSharedCacheEvenWhenForced() async throws {
        let stub = HTTPStub([])
        let client = MioAnnouncementsClient(session: stub.session, readCache: { XCTFail(); return nil },
                                            saveCache: { _ in XCTFail() })
        let feed = try await client.load(isMock: true, force: true)
        XCTAssertFalse(feed.items.isEmpty)
        XCTAssertTrue(feed.items.allSatisfy { $0.url == nil })
        XCTAssertTrue(stub.requests.isEmpty)
    }

    func testLinks_OnlyOpenOfficialHTTPSAnnouncements() throws {
        XCTAssertTrue(MioAnnouncement.isOfficialURL(try XCTUnwrap(MioAnnouncement.archiveURL)))
        for string in ["https://www.iijmio.jp.invalid/info/iij/1.html", "https://www.iijmio.jp/auth/login/",
                       "https://user@www.iijmio.jp/info/", "https://www.iijmio.jp:8080/info/",
                       "https://www.iijmio.jp/info/../auth/", "http://www.iijmio.jp/info/iij/", "file:///info/iij/"] {
            XCTAssertFalse(MioAnnouncement.isOfficialURL(try XCTUnwrap(URL(string: string))), string)
        }
    }

    func testHeadline_SplitsOnlyLeadingBracketTagsFromTitle() {
        func headline(_ title: String) -> (tags: [String], text: String) {
            MioAnnouncement(title: title, publishedAt: Date(), url: nil).headline
        }
        let tagged = headline("【更新】【 重要 】\u{3000}メンテナンスのお知らせ")
        XCTAssertEqual(tagged.tags, ["更新", "重要"])
        XCTAssertEqual(tagged.text, "メンテナンスのお知らせ")
        // 本文が残らない見出しや、先頭以外・空・閉じていない括弧は見出しのまま表示する。
        for title in ["【更新】", "端末追加【更新】", "【】本文", "【閉じない見出し"] {
            let plain = headline(title)
            XCTAssertEqual(plain.tags, [], title)
            XCTAssertEqual(plain.text, title)
        }
    }

    func testDates_RecentLabelsNewBadgeAndMonthGroupsUseJapanTime() throws {
        let iso = ISO8601DateFormatter()
        func item(_ utc: String) throws -> MioAnnouncement {
            MioAnnouncement(title: utc, publishedAt: try XCTUnwrap(iso.date(from: utc)), url: nil)
        }
        let now = try XCTUnwrap(iso.date(from: "2026-12-20T03:00:00Z")) // 日本時間 12/20 12:00

        XCTAssertEqual(try item("2026-12-19T15:10:00Z").recentDateLabel(now: now), "今日")
        XCTAssertEqual(try item("2026-12-19T14:59:59Z").recentDateLabel(now: now), "昨日")
        XCTAssertEqual(try item("2026-12-13T15:00:00Z").recentDateLabel(now: now), "6日前")
        XCTAssertNil(try item("2026-12-13T14:59:59Z").recentDateLabel(now: now))
        XCTAssertEqual(try item("2026-12-21T00:00:00Z").recentDateLabel(now: now), "今日")

        XCTAssertTrue(try item("2026-12-17T03:00:01Z").isNew(now: now))
        XCTAssertFalse(try item("2026-12-17T03:00:00Z").isNew(now: now))
        XCTAssertTrue(try item("2026-12-21T00:00:00Z").isNew(now: now))

        XCTAssertEqual(try item("2026-12-19T15:10:00Z").weekdayLabel, "日")
        XCTAssertEqual(try item("2026-12-19T14:59:59Z").weekdayLabel, "土")

        let groups = MioAnnouncement.groupedByMonth(try [
            item("2026-12-31T15:30:00Z"), item("2026-12-31T14:00:00Z"),
            item("2026-11-30T16:00:00Z"), item("2026-11-30T14:00:00Z")
        ])
        XCTAssertEqual(groups.map(\.title), ["2027年1月", "2026年12月", "2026年11月"])
        XCTAssertEqual(groups.map(\.items.count), [1, 2, 1])
    }
}
