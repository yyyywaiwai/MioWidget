import Foundation
import XCTest
@testable import IIJFetcher

final class ThirtyDayUsageClientTests: XCTestCase {
    private let login = "https://www.iijmio.jp/api/member/login"
    private let warmup = "https://www.iijmio.jp/auth/login/"
    private let daily = "https://www.iijmio.jp/service/setup/hdc/viewdailydata/"

    func testDailyUsage_FetchesDetailWithEscapedFormAndReusesSession() async throws {
        let table: [HTTPStub.Reply] = [
            #"<form><input name="hdoCode" value="hdo01"><input name="_csrf" value="a+b=c"></form>"#,
            """
            <div class="viewdata"><div class="viewdata-title">回線</div>
            <table class="viewdatatbl"><tr><td>2026/02/13</td><td>12 MB</td><td>3 MB</td></tr></table></div>
            """
        ]
        let stub = HTTPStub(["{}", "{}"] + table + table + [.http(401), "{}", "{}"] + table)
        let client = stub.history
        let services = try await client.fetchThirtyDays(credentials: fixtureCredentials)
        let second = try await client.fetchThirtyDays(credentials: fixtureCredentials)
        XCTAssertEqual(services, second)
        XCTAssertEqual(services.first?.lineID, "hdo01")
        XCTAssertEqual(services.first?.entries.first?.highSpeedMB, 12)
        let requests = stub.requests
        XCTAssertEqual(stub.urls, [warmup, login, daily, daily, daily, daily])
        XCTAssertEqual(requests.compactMap(\.httpMethod), ["GET", "POST", "GET", "POST", "GET", "POST"])
        guard requests.count == 6 else { return }
        XCTAssertEqual(try JSONDecoder().decode(Credentials.self, from: requests[1].bodyData()), fixtureCredentials)
        XCTAssertEqual(requests[1].value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(requests[3].value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
        let form = try String(decoding: requests[3].bodyData(), as: UTF8.self)
        XCTAssertEqual(Set(form.components(separatedBy: "&")), ["hdoCode=hdo01", "_csrf=a%2Bb%3Dc"])
        client.clearPersistedSession()
        let restored = try await client.fetchThirtyDays(retryingWith: fixtureCredentials)
        XCTAssertEqual(restored, services)
        XCTAssertEqual(Array(stub.urls.dropFirst(requests.count)), [daily, warmup, login, daily, daily])
    }

    func testDailyUsage_RetriesAuthenticationOnlyOnceAndNeverRetriesServerFailure() async throws {
        for status in [401, 403, 419, 500] {
            let replies: [HTTPStub.Reply] = ["{}", "{}", .http(status)]
            let stub = HTTPStub(replies + replies)
            do {
                _ = try await stub.history.fetchThirtyDays(credentials: fixtureCredentials)
                XCTFail("Expected HTTP failure")
            } catch ThirtyDayUsageError.httpError(let code) {
                XCTAssertEqual(code, status)
            }
            let attempt = [warmup, login, daily]
            XCTAssertEqual(stub.urls, status == 500 ? attempt : attempt + attempt)
        }
    }

    func testDailyUsage_DistinguishesExpiredSessionAndRejectedLogin() async {
        let stub = HTTPStub([#"{"error":"ERROR_CODE_032"}"#, "{}", #"{"error":"WARNING_CODE_008"}"#])
        let client = stub.history
        for input in [nil, fixtureCredentials] {
            do {
                _ = try await client.fetchThirtyDays(credentials: input)
                XCTFail("Expected session or login failure")
            } catch {
                XCTAssertEqual(client.isAuthenticationError(error), input == nil)
                if input != nil { XCTAssertEqual(error.localizedDescription, "ユーザー名またはパスワードが間違っています") }
            }
        }
        XCTAssertEqual(stub.urls, [daily, warmup, login])
    }
}
