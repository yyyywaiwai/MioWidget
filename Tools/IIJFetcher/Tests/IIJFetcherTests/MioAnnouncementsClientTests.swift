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
}
