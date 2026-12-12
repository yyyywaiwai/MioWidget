import Foundation
import XCTest
@testable import IIJFetcher

final class UsageAlertTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_791_471_600) // 2026-10-09 00:00 JST
    private var nextDay: Date { now.addingTimeInterval(24 * 3600) }

    private func payload(at date: Date? = nil, daily: Double? = 101, low: Double? = nil, monthly: Double? = 2,
                         hasData: Bool = true, historyFetchedAt: Date? = nil) -> AggregatePayload {
        let date = date ?? now
        let calendar = UsageDateLabel.calendar
        let period = "\(calendar.component(.year, from: date))-\(calendar.component(.month, from: date))"
        let label = period + "-\(calendar.component(.day, from: date))"
        return fixturePayload(at: date,
                              daily: [service("line", [day(label, daily, low, hasData: hasData)])],
                              monthly: [service("line", [month(period, monthly, hasData: hasData)])],
                              historyFetchedAt: historyFetchedAt)
    }

    private func alerts(_ payload: AggregatePayload, account: String = "account-1",
                        settings: UsageAlertSettings = UsageAlertSettings(
                            isEnabled: true, monthlyThresholdMB: 1024, dailyThresholdMB: 100),
                        now: Date? = nil, daily: [DailyUsageService]? = nil) -> [UsageAlert] {
        UsageAlert.candidates(payload: payload, freshDailyUsage: daily ?? payload.dailyUsage,
                              settings: settings, accountID: account, now: now ?? self.now)
    }

    func testUsageAlerts_CurrentPeriodsAndValidMeasurementsOnly() throws {
        let current = payload()
        let first = alerts(current)
        XCTAssertEqual(first.count, 2)
        XCTAssertEqual(first, alerts(current))
        XCTAssertTrue(first.allSatisfy { !$0.identifier.contains("account") && !$0.body.filter(\.isNumber).contains("07000000001") })
        XCTAssertTrue(Set(first.map(\.identifier)).isDisjoint(with: alerts(current, account: "account-2").map(\.identifier)))
        XCTAssertTrue(alerts(current, settings: .default).isEmpty)
        XCTAssertTrue(alerts(current, account: "").isEmpty)
        XCTAssertTrue(alerts(current, settings: UsageAlertSettings(
            isEnabled: true, monthlyThresholdMB: -1, dailyThresholdMB: 0)).isEmpty)
        XCTAssertTrue(alerts(payload(daily: 100, monthly: 1)).isEmpty)
        XCTAssertTrue(alerts(payload(daily: nil, monthly: nil)).isEmpty)
        XCTAssertTrue(alerts(payload(hasData: false)).isEmpty)
        XCTAssertTrue(alerts(payload(daily: .nan, monthly: .infinity)).isEmpty)
        XCTAssertTrue(alerts(payload(daily: -1, monthly: -1)).isEmpty)
        XCTAssertEqual(alerts(current, daily: []).count, 1)
        XCTAssertEqual(alerts(payload(historyFetchedAt: now.addingTimeInterval(-60))).count, 1)
        XCTAssertFalse(UsageAlertSettings.default.needsFreshMonthlyUsage)
        XCTAssertTrue(UsageAlertSettings(isEnabled: true, monthlyThresholdMB: 1, dailyThresholdMB: nil).needsFreshMonthlyUsage)

        let nextMonth = try XCTUnwrap(UsageDateLabel.calendar.date(byAdding: .month, value: 1, to: now))
        XCTAssertEqual(alerts(current, now: nextDay).count, 1)
        XCTAssertEqual(alerts(payload(at: now.addingTimeInterval(-1))).count, 1)
        XCTAssertTrue(alerts(current, now: nextMonth).isEmpty)
        let tomorrow = alerts(payload(at: nextDay), now: nextDay)
        XCTAssertEqual(tomorrow.count, 2)
        XCTAssertEqual(first.first?.identifier, tomorrow.first?.identifier)
        XCTAssertNotEqual(first.last?.identifier, tomorrow.last?.identifier)

        let withLowSpeed = payload(daily: 90, low: 11, monthly: nil)
        XCTAssertEqual(alerts(withLowSpeed).count, 1)
        let unrelated = service("deleted-line", try XCTUnwrap(withLowSpeed.dailyUsage.first).entries)
        XCTAssertTrue(alerts(withLowSpeed, daily: [unrelated]).isEmpty)
    }

    func testDelivery_DeduplicationFailureRetryAndConcurrentRefresh() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let delivery = UsageAlertDelivery(directory: directory)
        let candidates = alerts(payload())
        XCTAssertEqual(candidates.count, 2)
        var sent: [UsageAlert] = []
        do {
            try await delivery.deliver(candidates, now: now) { alert in
                if alert == candidates.last { throw CocoaError(.fileWriteUnknown) }
                sent.append(alert)
                // 別インスタンス（Widget側）との競合でも配送を重ねない。
                try await UsageAlertDelivery(directory: directory).deliver(candidates, now: self.now) { _ in
                    XCTFail("Concurrent delivery must not enter the locked section")
                }
            }
            XCTFail("A rejected notification must propagate an error")
        } catch CocoaError.fileWriteUnknown {}
        XCTAssertEqual(sent, Array(candidates.prefix(1)))

        try await delivery.deliver(candidates, now: now) { sent.append($0) }
        XCTAssertEqual(sent, candidates)
        try await UsageAlertDelivery(directory: directory).deliver(candidates, now: now) { _ in
            XCTFail("A fresh instance must retain delivery history")
        }
        try await delivery.deliver(alerts(payload(at: nextDay), now: nextDay), now: nextDay) { sent.append($0) }
        XCTAssertEqual(sent.count, 3)
        try await delivery.deliver([UsageAlert(identifier: "expired", body: "", expiresAt: now)], now: nextDay) { _ in
            XCTFail("Expired periods must not notify")
        }

        try Data("broken".utf8).write(to: directory.appendingPathComponent("usage-alert-delivery.json"))
        do {
            try await delivery.deliver(candidates, now: now) { _ in
                XCTFail("Corrupt history must not cause a notification flood")
            }
            XCTFail("Corrupt history must be reported")
        } catch is DecodingError {}
    }
}
