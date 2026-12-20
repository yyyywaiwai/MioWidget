import XCTest
@testable import IIJFetcher

final class PayloadRefreshPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_791_810_000)

    private func daily(_ id: String, _ amount: Double) -> DailyUsageService {
        service(id, [day("2026-10-12", amount)])
    }

    func testHistoryReuse_RequiresCacheFromSameTokyoDayAndNoForcedUpdate() throws {
        let midnight = try XCTUnwrap(UsageDateLabel.calendar.date(from: DateComponents(year: 2026, month: 10, day: 13)))
        let before = midnight.addingTimeInterval(-1)
        let cached = fixturePayload(at: before)
        func canReuse(_ payload: AggregatePayload?, force: Bool = false, monthly: Bool = false, at date: Date) -> Bool {
            PayloadRefreshPolicy.canReuseHistory(cached: payload, forceUpdate: force,
                                                 needsFreshMonthlyUsage: monthly, now: date)
        }
        XCTAssertTrue(canReuse(cached, at: before))
        XCTAssertFalse(canReuse(cached, at: midnight))
        XCTAssertFalse(canReuse(nil, at: before))
        XCTAssertFalse(canReuse(cached, force: true, at: before))
        XCTAssertFalse(canReuse(cached, monthly: true, at: before))
    }

    func testTopMerge_PreservesHistoryTimestampAndBillingButUsesFreshDailyValues() throws {
        let cached = fixturePayload(at: now, daily: [daily("line", 100)])
        let fresh = [daily("line", 200)]
        let fetchedAt = now.addingTimeInterval(60)
        let result = try XCTUnwrap(PayloadRefreshPolicy.mergingTop(cached.top, dailyUsage: fresh, into: cached, now: fetchedAt))
        XCTAssertEqual(result.fetchedAt, fetchedAt)
        XCTAssertEqual(result.historyFetchedAt, cached.historyFetchedAt)
        XCTAssertEqual(result.bill.billList.first?.totalAmount, 1000)
        XCTAssertEqual(result.dailyUsage, fresh)
        XCTAssertNil(result.thirtyDayUsage)
    }

    func testTopMerge_RejectsChangedLinesAndAcceptsReordering() {
        let cached = fixturePayload(at: now, top: traffic(["a", "b"]))
        XCTAssertNotNil(PayloadRefreshPolicy.mergingTop(traffic(["b", "a"]), dailyUsage: [], into: cached))
        for ids in [["a"], ["a", "c"], []] {
            XCTAssertNil(PayloadRefreshPolicy.mergingTop(traffic(ids), dailyUsage: [], into: cached))
        }
    }

    func testRetainingHistory_KeepsOnlyCurrentLinesWithoutReplacingGAPI() {
        var cached = fixturePayload(at: now, top: traffic(["a", "b"]))
        cached.thirtyDayUsage = [daily("a", 999), daily("b", 999)]
        let fresh = fixturePayload(at: now, top: traffic(["a"]), daily: [daily("a", 100)])
        let result = PayloadRefreshPolicy.retainingHistory(in: fresh, from: cached)
        XCTAssertEqual(result.thirtyDayUsage, [daily("a", 999)])
        XCTAssertEqual(result.dailyUsage, fresh.dailyUsage)
        XCTAssertEqual(result.dailyUsageWithHistory, fresh.dailyUsage)
        XCTAssertNil(PayloadRefreshPolicy.retainingHistory(in: fresh, from: nil).thirtyDayUsage)
    }

    func testConcurrentHighSpeedChange_OnlyProtectsChangedLineDuringOlderFetch() throws {
        let data = try JSONDecoder().decode(GAPIDataTrafficResponse.self, from: gapiFixture("dataTraffic"))
        var cached = fixturePayload(at: now, top: MyIIJmioPayloadMapper.top(dataTraffic: data))
        let previous = try XCTUnwrap(WidgetSnapshot(payload: cached))
        var fetched = cached
        // 取得中にウィジェットから1回線目を変更。2回線目は今回の通信で新しい設定が届く。
        cached.top.serviceInfoList[0].highSpeedEnabled = false
        fetched.top.serviceInfoList[1].highSpeedEnabled = false
        let result = PayloadRefreshPolicy.retainingHistory(in: fetched, from: cached, beforeSwitch: previous)
        XCTAssertEqual(result.top.serviceInfoList.map(\.highSpeedEnabled), [false, false])
        let later = PayloadRefreshPolicy.retainingHistory(in: fetched, from: cached)
        XCTAssertEqual(later.top.serviceInfoList.map(\.highSpeedEnabled), [true, false])
    }
}
