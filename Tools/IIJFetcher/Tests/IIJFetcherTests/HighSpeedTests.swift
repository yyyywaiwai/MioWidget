import Foundation
import XCTest
@testable import IIJFetcher

final class HighSpeedTests: XCTestCase {
    private let login: HTTPStub.Reply = #"{"mioId":"fixture","token":"bearer"}"#

    private func top() throws -> TrafficSummary {
        let traffic = try JSONDecoder().decode(GAPIDataTrafficResponse.self, from: gapiFixture("dataTraffic"))
        return MyIIJmioPayloadMapper.top(dataTraffic: traffic)
    }

    func testHighSpeed_OnlyEnablesControlsForUnambiguousLineAndKnownStatus() throws {
        var summary = try top()
        XCTAssertEqual(summary.serviceInfoList.map(\.highSpeedEnabled), [true, true])
        XCTAssertEqual(summary.switchableLine(id: "hdu00000002")?.serviceCode, "hdd00000002")
        XCTAssertNil(summary.switchableLine(id: "missing"))
        summary.serviceInfoList.append(summary.serviceInfoList[0])
        XCTAssertNil(summary.switchableLine(id: "hdu00000001"))
        let traffic: GAPIDataTrafficResponse = try decode("""
        {"dataTraffic":{"hdcList":[
         {"serviceCode":"A","lineServiceCode":"1","thisMonthDataList":{"couponStatus":"0"}},
         {"serviceCode":"B","lineServiceCode":"2","thisMonthDataList":{"couponStatus":9}},
         {"serviceCode":"C","lineServiceCode":"3"},
         {"serviceCode":"D","thisMonthDataList":{"couponStatus":1}}
        ]}}
        """)
        let mapped = MyIIJmioPayloadMapper.top(dataTraffic: traffic)
        XCTAssertEqual(mapped.serviceInfoList.map(\.highSpeedEnabled), [false, nil, nil, nil])
        XCTAssertNil(mapped.switchableLine(id: "D"))
        let legacy: TrafficSummary = try decode(#"{"serviceInfoList":[{"id":"old","serviceCode":"old"}]}"#)
        XCTAssertNil(legacy.switchableLine(id: "old"))
    }

    func testHighSpeed_SendsNumericTargetForSelectedSharedLine() async throws {
        let stub = HTTPStub([login, """
        {"statusCode":"200","mioId":"fixture","serviceCode":"hdd00000002","lineServiceCode":"hdu00000002","couponStatus":0}
        """])
        let line = try XCTUnwrap(top().switchableLine(id: "hdu00000002"))
        try await stub.gapi.setHighSpeed(enabled: false, line: line, session: stub.gapi.session(for: fixtureCredentials))
        XCTAssertEqual(stub.requests.count, 2)
        let request = try XCTUnwrap(stub.requests.last)
        XCTAssertEqual(request.url?.absoluteString, "https://gapi.iijmio.jp/couponStatus")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertTrue(request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer bearer,") == true)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.bodyData()) as? [String: Any])
        XCTAssertEqual(body["serviceCode"] as? String, line.serviceCode)
        XCTAssertEqual(body["lineServiceCode"] as? String, line.id)
        XCTAssertEqual(body["couponStatus"] as? Int, 0)
    }

    func testHighSpeed_WrongResponseIsNotSuccessfulOrRetried() async throws {
        let line = try XCTUnwrap(top().serviceInfoList.first)
        let replies: [HTTPStub.Reply] = [
            #"{"mioId":"fixture","serviceCode":"hdc00000001","lineServiceCode":"other","couponStatus":0,"statusCode":"200"}"#,
            #"{"mioId":"fixture","serviceCode":"hdc00000001","lineServiceCode":"hdu00000001","couponStatus":"1","statusCode":200}"#,
            #"{"mioId":"other","serviceCode":"hdc00000001","lineServiceCode":"hdu00000001","couponStatus":0,"statusCode":200}"#,
            #"{"statusCode":"200","couponStatus":0}"#
        ]
        for reply in replies {
            let stub = HTTPStub([login, reply])
            do {
                try await stub.gapi.setHighSpeed(enabled: false, line: line, session: stub.gapi.session(for: fixtureCredentials))
                XCTFail("Expected rejected change")
            } catch let error as HighSpeedError {
                XCTAssertEqual(error, .unconfirmed)
            }
            XCTAssertEqual(stub.requests.count, 2)
        }
    }

    func testHighSpeed_RateLimitShowsMyIIJmioAlertWithoutRetrying() async throws {
        let line = try XCTUnwrap(top().serviceInfoList.first)
        let request = AppRefreshRequest.highSpeed(lineID: line.id, enabled: false)
        let replies: [HTTPStub.Reply] = [.http(429), #"{"statusCode":"429"}"#]
        for reply in replies {
            let stub = HTTPStub([login, reply])
            do {
                try await stub.gapi.setHighSpeed(enabled: false, line: line, session: stub.gapi.session(for: fixtureCredentials))
                XCTFail("Expected rate limit")
            } catch let error as HighSpeedError {
                XCTAssertEqual(error, .tooFrequent)
                let state = AppLoadState.failure(for: request, error: error)
                XCTAssertEqual(HighSpeedError.alertTitle, "高速データ通信切替エラー")
                XCTAssertEqual(state.highSpeedErrorMessage, "1分以上時間を空けてから再度お試しください。")
                XCTAssertNil(state.pendingHighSpeed(for: line.id))
                XCTAssertNotEqual(state.errorID, AppLoadState.failure(for: request, error: error).errorID)
            }
            XCTAssertEqual(stub.requests.count, 2)
        }
    }

    func testHighSpeed_OtherFailuresDoNotAskTheUserToWaitAMinute() {
        let request = AppRefreshRequest.highSpeed(lineID: "A", enabled: true)
        let errors: [Error] = [HighSpeedError.updating, HighSpeedError.unconfirmed, URLError(.notConnectedToInternet),
                               WidgetRefreshError.missingCredentials, MyIIJmioAPIError.httpError(500)]
        for error in errors {
            let state = AppLoadState.failure(for: request, error: error)
            XCTAssertNotNil(state.highSpeedErrorMessage)
            XCTAssertNotEqual(state.highSpeedErrorMessage, HighSpeedError.tooFrequent.localizedDescription)
        }
        XCTAssertNil(AppLoadState.failure(for: .manual, error: MyIIJmioAPIError.httpError(429)).highSpeedErrorMessage)
    }

    func testShortcutHighSpeed_ResolvesOperationAndTargetLineWithoutFallingBackOnMissingID() throws {
        XCTAssertEqual(HighSpeedOperation.turnOn.resolve(current: false), true)
        XCTAssertEqual(HighSpeedOperation.turnOn.resolve(current: true), true)
        XCTAssertEqual(HighSpeedOperation.turnOff.resolve(current: true), false)
        XCTAssertEqual(HighSpeedOperation.turnOff.resolve(current: false), false)
        XCTAssertEqual(HighSpeedOperation.toggle.resolve(current: true), false)
        XCTAssertEqual(HighSpeedOperation.toggle.resolve(current: false), true)

        var summary = try top()
        let first = try summary.resolveShortcutLine(id: nil)
        XCTAssertEqual(first.line.id, "hdu00000001")
        XCTAssertEqual(first.number, 1)
        XCTAssertEqual(try summary.resolveShortcutLine(id: "  ").line.id, "hdu00000001")

        let second = try summary.resolveShortcutLine(id: "hdu00000002")
        XCTAssertEqual(second.line.id, "hdu00000002")
        XCTAssertEqual(second.number, 2)

        XCTAssertThrowsError(try summary.resolveShortcutLine(id: "missing")) { error in
            XCTAssertEqual(error as? HighSpeedError, .unavailable)
        }
        summary.serviceInfoList[0].highSpeedEnabled = nil
        XCTAssertThrowsError(try summary.resolveShortcutLine(id: nil)) { error in
            XCTAssertEqual(error as? HighSpeedError, .unavailable)
        }
    }
}
