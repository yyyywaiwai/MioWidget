import Foundation
import XCTest
@testable import IIJFetcher

final class GAPIAppVersionTests: XCTestCase {
    func testValidated_AcceptsDottedNumbersAndRejectsHeaderBreakingText() {
        XCTAssertEqual(GAPIAppVersion.validated(" 3.3.2\n"), "3.3.2")
        for valid in ["4", "10.0", "3.3.2", "1.2.3.4"] {
            XCTAssertEqual(GAPIAppVersion.validated(valid), valid)
        }
        for invalid in ["", "3.", ".3", "3..2", "1.2.3.4.5", "v3.3.2", "3.3.2,Bearer x", "3.3.2\r\nX: y", "３.３.２",
                        String(repeating: "9", count: 33)] {
            XCTAssertNil(GAPIAppVersion.validated(invalid), invalid)
        }
    }

    func testOverride_DropsDefaultAndInvalidValuesSoFutureDefaultsApply() {
        XCTAssertEqual(GAPIAppVersion.override(for: "9.9.9"), "9.9.9")
        XCTAssertNil(GAPIAppVersion.override(for: GAPIAppVersion.defaultValue))
        XCTAssertNil(GAPIAppVersion.override(for: "invalid"))
        XCTAssertNil(GAPIAppVersion.override(for: nil))
    }

    func testAuthenticatedRequests_UseVersionIssuedWithToken() async throws {
        let stub = HTTPStub([#"{"lineInfo":{}}"#])
        let client = MyIIJmioAPIClient(debugResponsesEnabled: false, persistSession: false, session: stub.session,
                                       appVersion: "9.9.9")
        let session = MyIIJmioSession(token: "fixture-token", mioId: "fixture-id", contractorName: nil,
                                      appVersion: "1.0.0", createdAt: Date())
        _ = try? await client.fetchAll(session: session)
        XCTAssertEqual(stub.requests.first?.value(forHTTPHeaderField: "Authorization"),
                       "Bearer fixture-token,appVersion=1.0.0")
    }

    func testAppStoreLookup_AnonymousRequestReadsMatchingBundleOnly() async throws {
        let body = """
        {"resultCount":2,"results":[
          {"bundleId":"jp.ad.iij.other","version":"9.9.9"},
          {"bundleId":"jp.ad.iij.my-iijmio","version":"3.3.2","currentVersionReleaseDate":"2026-11-04T01:20:00Z"}
        ]}
        """
        let stub = HTTPStub([.data(Data(body.utf8))])
        let release = try await MyIIJmioAppStoreLookup(session: stub.session).latestRelease()
        XCTAssertEqual(release, .init(version: "3.3.2",
                                      releasedAt: ISO8601DateFormatter().date(from: "2026-11-04T01:20:00Z")))
        XCTAssertEqual(stub.urls, ["https://itunes.apple.com/lookup?id=1574157265&country=jp"])
        let request = try XCTUnwrap(stub.requests.first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        XCTAssertFalse(request.httpShouldHandleCookies)
    }

    func testAppStoreLookup_RejectsMissingAppInvalidVersionAndHTTPFailure() async throws {
        let replies: [HTTPStub.Reply] = [
            #"{"resultCount":0,"results":[]}"#,
            #"{"results":[{"bundleId":"jp.ad.iij.other","version":"3.3.2"}]}"#,
            #"{"results":[{"bundleId":"jp.ad.iij.my-iijmio","version":"3.3.2 beta"}]}"#,
            #"{"results":[{"bundleId":"jp.ad.iij.my-iijmio"}]}"#,
            "bad JSON", .http(503), .timeout
        ]
        for reply in replies {
            let stub = HTTPStub([reply])
            do {
                _ = try await MyIIJmioAppStoreLookup(session: stub.session).latestRelease()
                XCTFail("Expected lookup failure for \(reply)")
            } catch {}
            XCTAssertEqual(stub.requests.count, 1)
        }
    }
}
