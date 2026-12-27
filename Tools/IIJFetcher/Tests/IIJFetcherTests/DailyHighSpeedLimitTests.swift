import Foundation
import XCTest
@testable import IIJFetcher

final class DailyHighSpeedLimitTests: XCTestCase {
    private let midnight = Date(timeIntervalSince1970: 1_791_471_600) // 2026-10-09 00:00 JST
    private let today = "2026-10-08"
    private let tomorrow = "2026-10-09"
    private var limit = DailyHighSpeedLimit()

    private func changes(_ fresh: [DailyUsageService], enabled: Bool = true, threshold: Int? = 150,
                         account: String = "account", code: String = "contract",
                         at date: Date? = nil) -> [DailyHighSpeedLimit.Change] {
        let top = TrafficSummary(serviceInfoList: ["line1", "line2"].map {
            .init(id: $0, serviceCode: code, groupServiceCode: nil, totalCapacity: nil, remainingDataGB: nil,
                  planName: nil, phoneNo: "070-0000-0001", highSpeedEnabled: enabled)
        })
        return limit.changes(top: top, freshDailyUsage: fresh, limitMB: threshold,
                             accountID: account, now: date ?? midnight.addingTimeInterval(-1))
    }

    func testLimit_IndependentOfExistingUsageAlerts() throws {
        let legacy: UsageAlertSettings = try decode(#"{"isEnabled":true,"dailyThresholdMB":100}"#)
        XCTAssertEqual(legacy, UsageAlertSettings(isEnabled: true, dailyThresholdMB: 100))
        let fresh = [service("line1", [day(today, 150)])]
        for threshold in [legacy.dailyHighSpeedLimitMB, 0, -1] {
            XCTAssertTrue(changes(fresh, threshold: threshold).isEmpty)
        }
        let settings = UsageAlertSettings(dailyHighSpeedLimitMB: 150)
        XCTAssertFalse(settings.isEnabled)
        XCTAssertTrue(settings.needsFreshHistory)
        XCTAssertFalse(legacy.needsFreshHistory)
        XCTAssertEqual(changes(fresh, threshold: settings.dailyHighSpeedLimitMB).first?.enabled, false)
    }

    func testLimit_UsesOnlyFreshHighSpeedUsageForEachLine() {
        XCTAssertTrue(changes([]).isEmpty)
        for entry in [day(today, 149, 500), day(today, nil, 500), day(today, 200, hasData: false),
                      day(today, .infinity), day(today, .nan), day("2026-10-07", 200)] {
            XCTAssertTrue(changes([service("line1", [entry])]).isEmpty)
        }
        let first = service("line1", [day(today, 150)])
        let second = service("line2", [day(today, 151)])
        XCTAssertEqual(changes([second, service("other", first.entries)]).map(\.lineID), ["line2"])
        XCTAssertEqual(changes([second, first]).map(\.lineID), ["line1", "line2"])
        XCTAssertTrue(changes([first, first]).isEmpty)
        XCTAssertTrue(changes([service("line1", [day(today, 150), day(today, 0)])]).isEmpty)
        XCTAssertTrue(changes([first], account: "").isEmpty)
    }

    func testRestore_OnlyConfirmedStopsForSameAccountAndLineAfterMidnight() throws {
        let stop = try XCTUnwrap(changes([service("line1", [day(today, 150)])]).first)
        let reset = [service("line1", [day(tomorrow, 0)]), service("line2", [day(tomorrow, 0)])]
        XCTAssertTrue(changes(reset, enabled: false, at: midnight).isEmpty)

        limit.recordSuccess(stop)
        let alert = try XCTUnwrap(stop.alert)
        XCTAssertEqual(alert.expiresAt, midnight)
        XCTAssertTrue(alert.body.contains("150 MB"))
        for value in ["account", "contract", "line1", "070-0000-0001"] {
            XCTAssertFalse((alert.identifier + alert.body).contains(value))
        }
        limit = try JSONDecoder().decode(DailyHighSpeedLimit.self, from: JSONEncoder().encode(limit))
        XCTAssertTrue(changes([service("line1", [day(today, 0)])], enabled: false).isEmpty)
        XCTAssertTrue(changes(reset, enabled: false, account: "another", at: midnight).isEmpty)
        XCTAssertTrue(changes(reset, account: "another", at: midnight).isEmpty)
        XCTAssertTrue(changes(reset, enabled: false, code: "different", at: midnight).isEmpty)
        for used: Double? in [nil, -1, 150] {
            let fresh = [service("line1", [day(tomorrow, used)])]
            XCTAssertTrue(changes(fresh, enabled: false, at: midnight).isEmpty)
        }
        let restore = changes(reset, enabled: false, at: midnight)
        XCTAssertEqual(restore.map(\.lineID), ["line1"])
        let change = try XCTUnwrap(restore.first)
        XCTAssertTrue(change.enabled)
        limit.recordSuccess(change)
        XCTAssertNil(change.alert)
        XCTAssertTrue(changes(reset, enabled: false, at: midnight).isEmpty)
    }

    func testManualOverride_PreventsRepeatStopAndNextDayRestore() throws {
        let fresh = [service("line1", [day(today, 180)])]
        let stop = try XCTUnwrap(changes(fresh).first)
        limit.recordSuccess(stop)
        limit.cancelRestore(lineID: stop.lineID)
        let reset = [service("line1", [day(tomorrow, 0)])]
        XCTAssertTrue(changes(reset, enabled: false, at: midnight).isEmpty)
        XCTAssertTrue(changes(fresh).isEmpty)
        XCTAssertEqual(changes([service("line1", [day(tomorrow, 150)])], at: midnight).first?.enabled, false)
    }

    func testExternalOverride_CancelsRestoreEvenWhenTodaysUsageIsMissing() throws {
        let stop = try XCTUnwrap(changes([service("line1", [day(today, 150)])]).first)
        limit.recordSuccess(stop)
        XCTAssertTrue(changes([], enabled: true).isEmpty)
        XCTAssertTrue(changes([service("line1", [day(tomorrow, 0)])], enabled: false, at: midnight).isEmpty)
    }
}
