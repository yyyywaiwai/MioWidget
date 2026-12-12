import XCTest
@testable import IIJFetcher

final class WidgetSnapshotTests: XCTestCase {
    private let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)
    private let service = WidgetServiceSnapshot(serviceName: "保存済みプラン", phoneNumber: "070-0000-0000",
                                                totalCapacityGB: 20, remainingGB: 12)
    private var cached: WidgetSnapshot { .init(fetchedAt: fetchedAt, primaryService: service) }
    private var deadline: Date { fetchedAt.addingTimeInterval(5) }
    private var active: WidgetSnapshot {
        .init(fetchedAt: fetchedAt, primaryService: service, isRefreshing: true, successUntil: deadline)
    }

    func testSnapshotCodable_PreservesFieldsAndAcceptsLegacyOrNullState() throws {
        let data = try JSONEncoder().encode(active)
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: data), active)

        func decode(_ object: [String: Any]) throws -> WidgetSnapshot {
            try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        }
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["fetchedAt", "primaryService", "isRefreshing", "successUntil"])
        XCTAssertThrowsError(try decode(object.filter { $0.key != "fetchedAt" }))

        object["isRefreshing"] = nil
        object["successUntil"] = nil
        XCTAssertEqual(try decode(object), cached)
        for key in ["primaryService", "isRefreshing", "successUntil"] { object[key] = NSNull() }
        XCTAssertEqual(try decode(object), WidgetSnapshot(fetchedAt: fetchedAt, primaryService: nil))
    }

    func testServiceRatios_ClampToZeroThroughOne() {
        let cases: [(Double, Double, Double, Double, Double)] = [
            (20, 12, 8, 0.4, 0.6), (20, 20, 0, 0, 1), (20, 25, 0, 0, 1),
            (20, 0, 20, 1, 0), (20, -5, 25, 1, 0), (0, 5, 0, 0, 0), (-10, 5, 0, 0, 0)
        ]
        for (total, remaining, used, usedRatio, remainingRatio) in cases {
            let value = WidgetServiceSnapshot(serviceName: "プラン", phoneNumber: "-", totalCapacityGB: total, remainingGB: remaining)
            let context = "total=\(total), remaining=\(remaining)"
            XCTAssertEqual(value.usedGB, used, accuracy: 0.000_001, context)
            XCTAssertEqual(value.usedRatio, usedRatio, accuracy: 0.000_001, context)
            XCTAssertEqual(value.remainingRatio, remainingRatio, accuracy: 0.000_001, context)
        }
    }

    func testSnapshotUpdates_ChangeOnlyRequestedFieldAndPreserveOriginal() {
        let refreshing = WidgetSnapshot(fetchedAt: fetchedAt, primaryService: service, isRefreshing: true)
        let successful = WidgetSnapshot(fetchedAt: fetchedAt, primaryService: service, successUntil: deadline)
        XCTAssertEqual(successful.updatingRefreshingState(true), active)
        XCTAssertEqual(refreshing.updatingSuccessUntil(deadline), active)
        XCTAssertFalse(successful.isRefreshing)
        XCTAssertNil(refreshing.successUntil)
        XCTAssertEqual(active.updatingRefreshingState(false), successful)
        XCTAssertEqual(active.updatingSuccessUntil(nil), refreshing)
    }

    func testShowsSuccess_ExpiresExactlyAtDeadline() {
        let successful = cached.updatingSuccessUntil(deadline)
        XCTAssertTrue(successful.showsSuccess(at: deadline.addingTimeInterval(-0.001)))
        XCTAssertFalse(successful.showsSuccess(at: deadline))
        XCTAssertFalse(successful.showsSuccess(at: deadline.addingTimeInterval(0.001)))
        XCTAssertFalse(cached.showsSuccess(at: fetchedAt))
    }

    func testPayloadSnapshot_UsesCurrentValuesThenFallbackAndPreservesTransientState() {
        let cases: [(Double?, Double?, WidgetSnapshot?, Double, Double)] = [
            (30, 18, active, 30, 18), (30, nil, cached, 30, 12), (nil, nil, cached, 20, 12),
            (0, 0, cached, 20, 0), (-10, 0, cached, 20, 0), (nil, 8, nil, 8, 8),
            (nil, 0, nil, 0.01, 0), (nil, -2, nil, 0.01, -2), (nil, nil, nil, 0.01, 0)
        ]
        let date = fetchedAt.addingTimeInterval(60)
        for (total, remaining, fallback, capacity, balance) in cases {
            let top = traffic(["line"], total: total, remaining: remaining)
            let payload = fixturePayload(at: date, top: top)
            let expected = WidgetServiceSnapshot(serviceName: "現在のプラン", phoneNumber: "070-0000-0001",
                                                 totalCapacityGB: capacity, remainingGB: balance)
            let snapshot = WidgetSnapshot(fetchedAt: date, primaryService: expected,
                                          isRefreshing: fallback?.isRefreshing ?? false, successUntil: fallback?.successUntil)
            XCTAssertEqual(WidgetSnapshot(payload: payload, fallback: fallback), snapshot, "\(top)")
        }
    }

    func testPayloadSnapshot_EmptyServicesReturnNilEvenWithFallback() {
        let payload = fixturePayload(at: fetchedAt, top: traffic([]))
        XCTAssertNil(WidgetSnapshot(payload: payload))
        XCTAssertNil(WidgetSnapshot(payload: payload, fallback: cached))
    }

    func testSchedule_RefreshesInThirtyMinutesAndAddsEntryOnlyForActiveSuccess() {
        let now = fetchedAt.addingTimeInterval(1)
        let refreshing = cached.updatingRefreshingState(true)
        let cases: [(WidgetSnapshot?, Bool)] = [
            (nil, false), (refreshing, false), (refreshing.updatingSuccessUntil(now.addingTimeInterval(-5)), false),
            (refreshing.updatingSuccessUntil(now), false), (active, true)
        ]
        XCTAssertEqual(WidgetTimelineSchedule.refreshInterval, 30 * 60)
        for (snapshot, needsClear) in cases {
            let schedule = WidgetTimelineSchedule(snapshot: snapshot, now: now)
            let first = snapshot?.fetchedAt ?? now
            XCTAssertEqual(schedule.entries.map(\.date), needsClear ? [first, deadline] : [first])
            XCTAssertEqual(schedule.entries.map(\.snapshot), needsClear ? [snapshot, refreshing] : [snapshot])
            XCTAssertEqual(schedule.refreshDate, now.addingTimeInterval(30 * 60))
        }
    }
}
