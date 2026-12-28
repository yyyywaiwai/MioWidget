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

    func testLimit_FollowsDailyAlertThresholdOnlyAfterOptIn() throws {
        var settings: UsageAlertSettings = try decode(#"{"isEnabled":true,"dailyThresholdMB":150}"#)
        XCTAssertFalse(settings.isHighSpeedAutoOffEnabled)
        XCTAssertNil(settings.dailyHighSpeedLimitMB)
        XCTAssertFalse(settings.needsFreshHistory)

        settings.isHighSpeedAutoOffEnabled = true
        XCTAssertEqual(try JSONDecoder().decode(UsageAlertSettings.self, from: JSONEncoder().encode(settings)), settings)
        XCTAssertTrue(settings.needsFreshHistory)
        let fresh = [service("line1", [day(today, 150)])]
        XCTAssertEqual(changes(fresh, threshold: settings.dailyHighSpeedLimitMB).first?.enabled, false)
        settings.dailyThresholdMB = 200
        XCTAssertEqual(settings.dailyHighSpeedLimitMB, 200)
        XCTAssertTrue(changes(fresh, threshold: settings.dailyHighSpeedLimitMB).isEmpty)
        settings.isEnabled = false
        XCTAssertNil(settings.dailyHighSpeedLimitMB)
        settings.isEnabled = true
        settings.isHighSpeedAutoOffEnabled = false
        XCTAssertNil(settings.dailyHighSpeedLimitMB)
        settings.isHighSpeedAutoOffEnabled = true
        settings.monthlyThresholdMB = 100
        for threshold in [nil, 0, -1] {
            settings.dailyThresholdMB = threshold
            XCTAssertNil(settings.dailyHighSpeedLimitMB)
        }
    }

    func testDelivery_AutoOffReplacesDailyAlertButNotTheOtherWayAround() async throws {
        let now = midnight.addingTimeInterval(-60)
        let settings = UsageAlertSettings(isEnabled: true, dailyThresholdMB: 150, isHighSpeedAutoOffEnabled: true)
        let fresh = [service("line1", [day(today, 151, 10)])]
        let payload = fixturePayload(at: now, top: traffic(["line1"]), daily: fresh)
        let daily = try XCTUnwrap(UsageAlert.candidates(payload: payload, freshDailyUsage: fresh, settings: settings,
                                                        accountID: "account", now: now).first)
        let autoOff = try XCTUnwrap(changes(fresh, threshold: settings.dailyHighSpeedLimitMB, at: now).first?.alert)
        XCTAssertEqual(autoOff.replacesIdentifier, daily.identifier)

        for alreadyNotified in [false, true] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: directory) }
            let delivery = UsageAlertDelivery(directory: directory)
            var sent: [UsageAlert] = []
            if alreadyNotified {
                try await delivery.deliver([daily], now: now) { sent.append($0) }
            }
            try await delivery.deliver([autoOff, daily], now: now) { sent.append($0) }
            XCTAssertEqual(sent, alreadyNotified ? [daily, autoOff] : [autoOff])
            try await delivery.deliver([autoOff, daily], now: now.addingTimeInterval(30)) { _ in
                XCTFail("The next refresh must not repeat either notification")
            }
        }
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
