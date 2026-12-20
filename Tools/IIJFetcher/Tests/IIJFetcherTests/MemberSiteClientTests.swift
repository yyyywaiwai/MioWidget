import Foundation
import XCTest
@testable import IIJFetcher

final class MemberSiteClientTests: XCTestCase {
    private let daily = "https://www.iijmio.jp/service/setup/hdc/viewdailydata/"
    private let summary = "https://www.iijmio.jp/api/member/getBillSummary"
    private let bills = #"{"billList":[{"month":"202601","billNoList":["A+1","B=2"],"totalAmount":1200}]}"#

    func testDailyUsage_SignsOnAndPostsEscapedFormWithoutMemberPassword() async throws {
        let stub = HTTPStub([
            #"{"mioId":"fixture","token":"bearer"}"#,
            #"{"mioId":"fixture","token":"once+a=b&c"}"#,
            .redirected(daily, #"<form><input name="hdoCode" value="hdo01"><input name="_csrf" value="a+b=c"></form>"#),
            """
            <div class="viewdata"><div class="viewdata-title">回線</div>
            <table class="viewdatatbl"><tr><td>2026/02/13</td><td>12 MB</td><td>3 MB</td></tr></table></div>
            """
        ])
        let session = try await stub.gapi.session(for: fixtureCredentials)
        let token = try await stub.gapi.frontToken(session: session)
        let services = try await stub.member.fetchThirtyDays(frontToken: token)
        XCTAssertEqual(services.first?.lineID, "hdo01")
        XCTAssertEqual(services.first?.entries.first?.highSpeedMB, 12)
        let requests = stub.requests
        XCTAssertEqual(requests.compactMap(\.httpMethod), ["POST", "GET", "GET", "POST"])
        guard requests.count == 4 else { return }
        XCTAssertEqual(stub.urls[1], "https://gapi.iijmio.jp/frontToken")
        XCTAssertTrue(requests[1].value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer bearer,") == true)
        XCTAssertTrue(stub.urls[2].hasPrefix("https://www.iijmio.jp/mobileappauth/signOn?"))
        XCTAssertTrue(stub.urls[2].contains("token=once%2Ba%3Db%26c"))
        let items = URLComponents(string: stub.urls[2])?.queryItems
        XCTAssertEqual(items?.first { $0.name == "nextUrl" }?.value, "/service/setup/hdc/viewdailydata/")
        XCTAssertEqual(items?.first { $0.name == "webView" }?.value, "true")
        XCTAssertEqual(stub.urls[3], daily)
        XCTAssertTrue(requests.suffix(2).allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == nil })
        XCTAssertEqual(requests[3].value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
        let form = try String(decoding: requests[3].bodyData(), as: UTF8.self)
        XCTAssertEqual(Set(form.components(separatedBy: "&")), ["hdoCode=hdo01", "_csrf=a%2Bb%3Dc"])
    }

    func testMemberSite_RejectsExpiredSessionOrUnexpectedRedirectWithoutPasswordFallback() async {
        let replies: [HTTPStub.Reply] = [.http(401), .http(403), .http(419), .http(500), .timeout,
                                       .redirected("https://www.iijmio.jp/auth/login/", bills),
                                       .redirected("https://unrelated.invalid/api/member/getBillSummary", bills)]
        for reply in replies {
            let stub = HTTPStub([reply])
            do {
                _ = try await stub.member.fetchBillSummary(frontToken: "token-to-redact")
                XCTFail("Expected member site error")
            } catch {
                XCTAssertTrue(error is MemberSiteError)
                XCTAssertFalse(error.localizedDescription.contains("token-to-redact"))
            }
            XCTAssertEqual(stub.requests.count, 1)
        }
    }

    func testFrontToken_RejectsEmptyOrMismatchedToken() async throws {
        for reply: HTTPStub.Reply in [#"{"token":""}"#, #"{"token":"once","mioId":"another"}"#] {
            let stub = HTTPStub([#"{"mioId":"fixture","token":"bearer"}"#, reply])
            let session = try await stub.gapi.session(for: fixtureCredentials)
            do {
                _ = try await stub.gapi.frontToken(session: session)
                XCTFail("Expected invalid token response")
            } catch MyIIJmioAPIError.invalidResponse {}
            XCTAssertEqual(stub.requests.count, 2)
        }
    }

    func testWebDetail_OnlyPostsNumbersFromCurrentSummaryUsingRepeatedFields() async throws {
        let stub = HTTPStub([.redirected(summary, bills), .redirected(summary, bills), .http(500),
                             .redirected(summary, #"{"billList":[]}"#)])
        let list = try await stub.member.fetchBillSummary(frontToken: "first")
        let entry = try XCTUnwrap(list.billList.first)
        do {
            _ = try await stub.member.fetchBillDetail(frontToken: "second", entry: entry)
            XCTFail("Expected detail failure")
        } catch MemberSiteError.httpError(500) {}
        let post = try XCTUnwrap(stub.requests.last)
        XCTAssertEqual(post.url?.absoluteString, "https://www.iijmio.jp/customer/bill/detail/")
        XCTAssertEqual(try String(decoding: post.bodyData(), as: UTF8.self), "billNoList=A%2B1&billNoList=B%3D2")
        do {
            _ = try await stub.member.fetchBillDetail(frontToken: "third", entry: entry)
            XCTFail("Expected stale selection to fail")
        } catch MemberSiteError.invalidSession {}
        XCTAssertEqual(stub.requests.compactMap(\.httpMethod), ["GET", "GET", "POST", "GET"])
    }
}
