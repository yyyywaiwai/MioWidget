import XCTest
@testable import IIJFetcher

final class WidgetSnapshotTests: XCTestCase {
    private let fetchedAt = Date(timeIntervalSince1970: 1_767_193_200) // 2026-01-01 00:00 JST
    private let line = WidgetServiceSnapshot(id: "line", number: 1, serviceName: "保存済みプラン", phoneSuffix: "0000",
                                             totalCapacityGB: 20, remainingGB: 12)
    private var cached: WidgetSnapshot { .init(fetchedAt: fetchedAt, services: [line]) }
    private var deadline: Date { fetchedAt.addingTimeInterval(5) }
    private var active: WidgetSnapshot {
        .init(fetchedAt: fetchedAt, services: [line], refreshStartedAt: fetchedAt, successUntil: deadline)
    }

    private func highSpeedPayload(at date: Date, enabled: String, disabled: String) -> AggregatePayload {
        var top = traffic([enabled, disabled])
        top.serviceInfoList[0].highSpeedEnabled = true
        top.serviceInfoList[1].highSpeedEnabled = false
        return fixturePayload(at: date, top: top)
    }

    func testSnapshotCodable_PreservesFieldsAndAcceptsLegacyOrNullState() throws {
        let data = try JSONEncoder().encode(active)
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: data), active)

        func decode(_ object: [String: Any]) throws -> WidgetSnapshot {
            try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        }
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["fetchedAt", "services", "bills", "refreshStartedAt", "successUntil"])
        XCTAssertThrowsError(try decode(object.filter { $0.key != "fetchedAt" }))

        object["refreshStartedAt"] = nil
        object["isRefreshing"] = true // 旧形式の開始時刻がない更新中フラグは無視する
        object["successUntil"] = nil
        XCTAssertEqual(try decode(object), cached)
        object["services"] = nil
        object["bills"] = nil
        object["primaryService"] = ["serviceName": "旧プラン", "phoneNumber": "070-0000-0000",
                                    "totalCapacityGB": 20, "remainingGB": 12]
        let legacy = try decode(object)
        XCTAssertEqual(legacy.services, [.init(id: "", number: 1, serviceName: "旧プラン", phoneSuffix: nil,
                                               totalCapacityGB: 20, remainingGB: 12)])
        let payload = fixturePayload(at: fetchedAt, top: traffic(["line"], total: nil, remaining: nil))
        XCTAssertNil(WidgetSnapshot(payload: payload, fallback: legacy)?.services.first?.remainingGB)
        for (total, remaining) in [(8.0, 8.0), (0.01, 0.0)] {
            object["primaryService"] = ["serviceName": "旧プラン", "totalCapacityGB": total, "remainingGB": remaining]
            let old = try XCTUnwrap(decode(object).services.first)
            XCTAssertNil(old.totalCapacityGB)
            XCTAssertNil(old.remainingRatio)
            XCTAssertEqual(old.remainingGB, remaining == 0 ? nil : remaining)
        }
        for key in ["primaryService", "isRefreshing", "successUntil"] { object[key] = NSNull() }
        XCTAssertEqual(try decode(object), WidgetSnapshot(fetchedAt: fetchedAt, services: []))
    }

    func testServiceRatios_ClampToZeroThroughOne() throws {
        let cases: [(Double, Double, Double, Double, Double)] = [
            (20, 12, 8, 0.4, 0.6), (20, 20, 0, 0, 1), (20, 25, 0, 0, 1),
            (20, 0, 20, 1, 0)
        ]
        for (total, remaining, used, usedRatio, remainingRatio) in cases {
            let value = WidgetServiceSnapshot(id: "line", number: 1, serviceName: "プラン", phoneSuffix: nil,
                                              totalCapacityGB: total, remainingGB: remaining)
            let context = "total=\(total), remaining=\(remaining)"
            XCTAssertEqual(try XCTUnwrap(value.usedGB), used, accuracy: 0.000_001, context)
            XCTAssertEqual(try XCTUnwrap(value.usedRatio), usedRatio, accuracy: 0.000_001, context)
            XCTAssertEqual(try XCTUnwrap(value.remainingRatio), remainingRatio, accuracy: 0.000_001, context)
        }
    }

    func testPayloadSnapshot_DistinguishesUnknownFromFullAndEmptyAfterReload() throws {
        let cases: [(Double?, Double?, Double?)] = [
            (nil, 8, nil), (0, 8, nil), (nil, nil, nil), (10, nil, nil), (nil, 0, nil),
            (8, 8, 1), (10, 0, 0)
        ]
        for (total, remaining, ratio) in cases {
            let payload = fixturePayload(at: fetchedAt, top: traffic(["A"], total: total, remaining: remaining))
            let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))
            let restored = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
            let service = try XCTUnwrap(restored.services.first)
            XCTAssertEqual(service.totalCapacityGB, total == 0 ? nil : total)
            XCTAssertEqual(service.remainingGB, remaining)
            XCTAssertEqual(service.remainingRatio, ratio)
            if ratio == nil {
                XCTAssertNil(service.usedGB)
                XCTAssertNil(service.usedRatio)
            }
        }
    }

    func testSnapshotUpdates_ChangeOnlyRequestedFieldAndPreserveOriginal() {
        let refreshing = WidgetSnapshot(fetchedAt: fetchedAt, services: [line], refreshStartedAt: fetchedAt)
        let successful = WidgetSnapshot(fetchedAt: fetchedAt, services: [line], successUntil: deadline)
        XCTAssertEqual(successful.updatingRefreshStart(fetchedAt), active)
        XCTAssertEqual(refreshing.updatingSuccessUntil(deadline), active)
        XCTAssertFalse(successful.isRefreshing(at: fetchedAt))
        XCTAssertNil(refreshing.successUntil)
        XCTAssertEqual(active.updatingRefreshStart(nil), successful)
        XCTAssertEqual(active.updatingSuccessUntil(nil), refreshing)
    }

    func testShowsSuccess_ExpiresExactlyAtDeadline() {
        let successful = cached.updatingSuccessUntil(deadline)
        XCTAssertTrue(successful.showsSuccess(at: deadline.addingTimeInterval(-0.001)))
        XCTAssertFalse(successful.showsSuccess(at: deadline))
        XCTAssertFalse(successful.showsSuccess(at: deadline.addingTimeInterval(0.001)))
        XCTAssertFalse(cached.showsSuccess(at: fetchedAt))
    }

    func testInterruptedRefresh_ExpiresOnTimelineEvenWithoutAnotherFetch() throws {
        let start = fetchedAt.addingTimeInterval(600)
        let timeout = start.addingTimeInterval(120)
        let interrupted = cached.updatingRefreshStart(start)
        let restored = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(interrupted))
        XCTAssertEqual(restored.refreshDeadline, timeout)
        XCTAssertFalse(restored.isRefreshing(at: start.addingTimeInterval(-1)))
        XCTAssertTrue(restored.canSkipAutomaticRefresh(at: timeout.addingTimeInterval(-1)))
        XCTAssertFalse(restored.canSkipAutomaticRefresh(at: timeout))
        let schedule = WidgetTimelineSchedule(snapshot: restored, now: start)
        XCTAssertEqual(schedule.entries.map(\.date), [start, timeout, fetchedAt.addingTimeInterval(86_400)])
        XCTAssertEqual(schedule.entries[1].snapshot, cached)
        XCTAssertFalse(restored.isRefreshing(at: timeout))
        let next = try XCTUnwrap(WidgetSnapshot(payload: fixturePayload(at: timeout), fallback: restored))
        XCTAssertNil(next.refreshStartedAt)

        let empty = WidgetSnapshot(fetchedAt: start, services: [], refreshStartedAt: start)
        XCTAssertEqual(WidgetTimelineSchedule(snapshot: empty, now: start).entries.map(\.date), [start, timeout])
        XCTAssertFalse(empty.canSkipAutomaticRefresh(at: timeout))
    }

    func testRefreshOwnership_OnlyCurrentUnexpiredOperationCanCommit() {
        let start = Date(timeIntervalSinceReferenceDate: 10_000)
        let later = start.addingTimeInterval(1)
        let idle = WidgetSnapshot(fetchedAt: start, services: [])
        let running = idle.updatingRefreshStart(start)
        XCTAssertFalse(idle.ownsRefresh(startedAt: start, at: later))
        XCTAssertTrue(running.ownsRefresh(startedAt: start, at: later))
        XCTAssertFalse(running.ownsRefresh(startedAt: start, at: start.addingTimeInterval(WidgetSnapshot.refreshTimeout)))
        let replacement = running.updatingRefreshStart(later)
        XCTAssertFalse(replacement.ownsRefresh(startedAt: start, at: later))
        XCTAssertTrue(replacement.ownsRefresh(startedAt: later, at: later))
        XCTAssertFalse(replacement.updatingRefreshStart(nil).ownsRefresh(startedAt: later, at: later))
    }

    func testAutomaticRefresh_UsesOnlyRecentNonemptyCache() {
        XCTAssertFalse(cached.canSkipAutomaticRefresh(at: fetchedAt.addingTimeInterval(-1)))
        XCTAssertTrue(cached.canSkipAutomaticRefresh(at: fetchedAt.addingTimeInterval(59)))
        XCTAssertFalse(cached.canSkipAutomaticRefresh(at: fetchedAt.addingTimeInterval(60)))
        XCTAssertFalse(WidgetSnapshot(fetchedAt: fetchedAt, services: []).canSkipAutomaticRefresh(at: fetchedAt))
    }

    func testControlRefresh_UsesThirtyMinuteWindowFromFetchOrSwitch() throws {
        XCTAssertFalse(cached.canSkipControlRefresh(at: fetchedAt.addingTimeInterval(-1)))
        XCTAssertTrue(cached.canSkipControlRefresh(at: fetchedAt.addingTimeInterval(1_799)))
        XCTAssertFalse(cached.canSkipControlRefresh(at: fetchedAt.addingTimeInterval(1_800)))
        XCTAssertFalse(WidgetSnapshot(fetchedAt: fetchedAt, services: []).canSkipControlRefresh(at: fetchedAt))

        let busy = WidgetSnapshot(fetchedAt: fetchedAt, services: [], refreshStartedAt: fetchedAt.addingTimeInterval(3_600))
        XCTAssertTrue(busy.canSkipControlRefresh(at: fetchedAt.addingTimeInterval(3_660)))

        let payload = highSpeedPayload(at: fetchedAt, enabled: "A", disabled: "B")
        let switchedAt = fetchedAt.addingTimeInterval(7_200)
        let switched = try XCTUnwrap(WidgetSnapshot(payload: payload, update: .highSpeed("A", switchedAt)))
        XCTAssertTrue(switched.canSkipControlRefresh(at: switchedAt.addingTimeInterval(1_799)))
        XCTAssertFalse(switched.canSkipControlRefresh(at: switchedAt.addingTimeInterval(1_800)))
    }

    func testPayloadSnapshot_UsesCurrentValuesThenFallbackAndPreservesTransientState() {
        let cases: [(Double?, Double?, WidgetSnapshot?, Double?, Double?)] = [
            (30, 18, active, 30, 18), (30, nil, cached, 30, 12), (nil, nil, cached, 20, 12),
            (0, 0, cached, 20, 0), (-10, 0, cached, 20, 0), (nil, 8, nil, nil, 8),
            (nil, 0, nil, nil, 0), (nil, -2, nil, nil, nil), (nil, nil, nil, nil, nil)
        ]
        let date = fetchedAt.addingTimeInterval(60)
        for (total, remaining, fallback, capacity, balance) in cases {
            let top = traffic(["line"], total: total, remaining: remaining)
            let payload = fixturePayload(at: date, top: top)
            let expected = WidgetServiceSnapshot(id: "line", number: 1, serviceName: "現在のプラン", phoneSuffix: "0001",
                                                 totalCapacityGB: capacity, remainingGB: balance,
                                                 remainingFetchedAt: balance == nil ? nil : remaining == nil ? fetchedAt : date)
            let snapshot = WidgetSnapshot(fetchedAt: date, services: [expected], bills: [.init(id: "2026年10月", value: 1000)],
                                          historyFetchedAt: date,
                                          refreshStartedAt: fallback?.refreshStartedAt, successUntil: fallback?.successUntil)
            XCTAssertEqual(WidgetSnapshot(payload: payload, fallback: fallback), snapshot, "\(top)")
        }
    }

    func testPayloadSnapshot_EmptyServicesReturnNilEvenWithFallback() {
        let payload = fixturePayload(at: fetchedAt, top: traffic([]))
        XCTAssertNil(WidgetSnapshot(payload: payload))
        XCTAssertNil(WidgetSnapshot(payload: payload, fallback: cached))
    }

    func testPayloadSnapshot_PreservesHistoryTimeAfterTopOnlyRefresh() throws {
        let payload = fixturePayload(at: deadline, historyFetchedAt: fetchedAt)
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))
        XCTAssertEqual(snapshot.fetchedAt, deadline)
        XCTAssertEqual(snapshot.historyFetchedAt, fetchedAt)
    }

    func testTopOnlyRefresh_TimestampsOnlyFreshValuesByLineIncludingZero() throws {
        let morning = fetchedAt.addingTimeInterval(8 * 3600)
        let noon = fetchedAt.addingTimeInterval(12 * 3600)
        let initial = fixturePayload(at: morning, top: traffic(["A", "B"]), daily: [
            service("A", [day("2026-01-01", 100)]), service("B", [day("2026-01-01", 10)])
        ])
        let fresh = [service("A", [day("2025-12-31", 30)]), service("B", [day("2026-01-01", 0)])]
        let merged = try XCTUnwrap(PayloadRefreshPolicy.mergingTop(traffic(["B", "A"]), dailyUsage: fresh,
                                                                    into: initial, now: noon))
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: merged, fallback: WidgetSnapshot(payload: initial),
                                                    update: .traffic(fresh)))
        XCTAssertEqual(snapshot.services.map(\.remainingFetchedAt), [noon, noon])
        XCTAssertEqual(snapshot.services.map(\.todayFetchedAt), [noon, morning])
        XCTAssertEqual(snapshot.services.map(\.dailyFetchedAt), [noon, noon])
        XCTAssertEqual(snapshot.services.map { $0.dailyMB["2026年01月01日"] }, [0, 100])
        XCTAssertEqual(snapshot.historyFetchedAt, morning)
    }

    func testThirtyDayRefresh_OnlyDatesValuesActuallySuppliedByHistory() throws {
        var payload = fixturePayload(at: fetchedAt, daily: [
            service("line", [day("2026-01-01", 100), day("2025-12-31", 12)])
        ])
        let initial = WidgetSnapshot(payload: payload)
        payload.thirtyDayUsage = [service("line", [day("2026-01-01", 999), day("2025-12-31", 19, 4)])]
        let history = try XCTUnwrap(WidgetSnapshot(payload: payload, fallback: initial, update: .thirtyDays(deadline)))
        XCTAssertEqual(history.services.first?.dailyMB["2025年12月31日"], 16)
        XCTAssertEqual(history.services.first?.dailyFetchedAt, deadline)
        XCTAssertEqual(history.services.first?.todayFetchedAt, fetchedAt)
        XCTAssertEqual(history.services.first?.remainingFetchedAt, fetchedAt)
        XCTAssertEqual(history.historyFetchedAt, fetchedAt)
        XCTAssertEqual(history.fetchedAt, fetchedAt)

        payload.thirtyDayUsage = [service("line", [day("2026-01-01", 999, 6)])]
        let now = deadline.addingTimeInterval(100)
        let today = try XCTUnwrap(WidgetSnapshot(payload: payload, fallback: history, update: .thirtyDays(now)))
        XCTAssertEqual(today.services.first?.dailyMB["2026年01月01日"], 106)
        XCTAssertEqual(today.services.first?.todayFetchedAt, now)
        XCTAssertEqual(today.services.first?.remainingFetchedAt, fetchedAt)
    }

    func testPayloadSnapshot_MatchesFallbackByLineIDAfterReorderingOrReplacement() throws {
        let second = WidgetServiceSnapshot(id: "B", number: 2, serviceName: line.serviceName, phoneSuffix: "0000",
                                           totalCapacityGB: 40, remainingGB: 7)
        let old = WidgetSnapshot(fetchedAt: fetchedAt, services: [line, second])
        let top = traffic(["B", "new", "line"], total: nil, remaining: nil)
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: fixturePayload(at: deadline, top: top), fallback: old))
        XCTAssertEqual(snapshot.services.map(\.id), ["B", "new", "line"])
        XCTAssertEqual(snapshot.services.map(\.number), [1, 2, 3])
        XCTAssertEqual(snapshot.services.map(\.remainingGB), [7, nil, 12])
        XCTAssertEqual(snapshot.services.map(\.totalCapacityGB), [40, nil, 20])
    }

    func testSelectedServices_RespectsOrderAndLimitAndFallsBackWhenNoSelectionRemains() throws {
        let payload = fixturePayload(at: fetchedAt, top: traffic(["A", "B", "C", "D", "E"]))
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))
        let ids = ["E", "missing", "E", "C", "A"]
        XCTAssertEqual(snapshot.selectedServices(ids: ids, limit: 1).map(\.id), ["E"])
        XCTAssertEqual(snapshot.selectedServices(ids: ids, limit: 2).map(\.id), ["E", "C"])
        XCTAssertEqual(snapshot.selectedServices(ids: ids, limit: 4).map(\.id), ["E", "C", "A"])
        XCTAssertEqual(snapshot.selectedServices(ids: ["missing"], limit: 2).map(\.id), ["A", "B"])
        XCTAssertEqual(snapshot.selectedServices(ids: [], limit: 4).map(\.id), ["A", "B", "C", "D"])
    }

    func testHighSpeedService_OnlyDefaultsWhenNoLineIsSpecifiedAndRejectsAmbiguousIDs() throws {
        let payload = highSpeedPayload(at: fetchedAt, enabled: "A", disabled: "B")
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))
        XCTAssertEqual(snapshot.highSpeedService(id: nil)?.id, "A")
        XCTAssertEqual(snapshot.highSpeedService(id: "B")?.id, "B")
        XCTAssertEqual(snapshot.services.map(snapshot.shortLineName), ["回線1", "回線2"])
        XCTAssertEqual(cached.shortLineName(for: line), "0000")
        XCTAssertNil(snapshot.highSpeedService(id: "missing"))
        XCTAssertEqual(snapshot.highSpeedState(for: "missing", at: fetchedAt), .unavailable)

        let invalid = fixturePayload(at: fetchedAt, top: traffic(["", "A", "A", "B"]))
        let ambiguous = try XCTUnwrap(WidgetSnapshot(payload: invalid))
        XCTAssertNil(ambiguous.highSpeedService(id: nil))
        for id in ["", "A"] {
            XCTAssertNil(ambiguous.highSpeedService(id: id))
            XCTAssertEqual(ambiguous.highSpeedState(for: id, at: fetchedAt), .unavailable)
        }
        XCTAssertEqual(ambiguous.highSpeedService(id: "B")?.id, "B")
    }

    func testHighSpeedState_PreservesOnAndOffButNeverReusesMissingValues() throws {
        let payload = highSpeedPayload(at: fetchedAt, enabled: "A", disabled: "B")
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))
        let restored = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(restored.highSpeedState(for: "A", at: fetchedAt), .current(true))
        XCTAssertEqual(restored.highSpeedState(for: "B", at: fetchedAt), .current(false))
        let busy = restored.updatingRefreshStart(fetchedAt)
        XCTAssertEqual(busy.highSpeedState(for: "B", at: deadline), .refreshing)
        let timeout = fetchedAt.addingTimeInterval(WidgetSnapshot.refreshTimeout)
        XCTAssertEqual(busy.highSpeedState(for: "B", at: timeout), .current(false))

        let next = fixturePayload(at: deadline, top: traffic(["B", "A"]))
        let unknown = try XCTUnwrap(WidgetSnapshot(payload: next, fallback: restored, update: .traffic([])))
        for id in ["A", "B"] {
            XCTAssertNil(unknown.highSpeedService(id: id)?.highSpeedEnabled)
            XCTAssertEqual(unknown.highSpeedState(for: id, at: deadline), .unknown)
        }
    }

    func testHighSpeedFailure_AffectsOnlyOneLineUntilFreshTrafficArrives() throws {
        let payload = highSpeedPayload(at: fetchedAt, enabled: "A", disabled: "B")
        var failed = try XCTUnwrap(WidgetSnapshot(payload: payload))
        failed.recordHighSpeedFailure(for: "B", error: URLError(.timedOut), at: fetchedAt)
        let restored = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(failed))
        XCTAssertEqual(restored.highSpeedState(for: "A", at: fetchedAt), .current(true))
        XCTAssertEqual(restored.highSpeedState(for: "B", at: fetchedAt), .failed)
        XCTAssertEqual(restored.highSpeedState(for: "B", at: fetchedAt.addingTimeInterval(60)), .failed)
        let history = try XCTUnwrap(WidgetSnapshot(payload: payload, fallback: restored, update: .thirtyDays(deadline)))
        XCTAssertEqual(history.highSpeedState(for: "B", at: deadline), .failed)
        let confirmed = highSpeedPayload(at: deadline, enabled: "B", disabled: "A")
        for update in [WidgetSnapshot.UsageUpdate.full, .traffic([])] {
            let fresh = try XCTUnwrap(WidgetSnapshot(payload: confirmed, fallback: history, update: update))
            XCTAssertNil(fresh.failedHighSpeedLineIDs)
            XCTAssertEqual(fresh.highSpeedState(for: "B", at: deadline), .current(true))
            XCTAssertEqual(fresh.highSpeedState(for: "A", at: deadline), .current(false))
        }
    }

    func testHighSpeedRateLimit_ExpiresOnTimelineWithoutSendingAnotherChange() throws {
        let payload = highSpeedPayload(at: fetchedAt, enabled: "A", disabled: "B")
        var snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))
        let retry = fetchedAt.addingTimeInterval(60)
        snapshot.recordHighSpeedFailure(for: "A", error: HighSpeedError.tooFrequent, at: fetchedAt)
        let restored = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(restored.highSpeedState(for: "A", at: retry.addingTimeInterval(-0.1)), .rateLimited(until: retry))
        XCTAssertEqual(restored.highSpeedState(for: "B", at: fetchedAt), .current(false))
        XCTAssertNil(restored.failedHighSpeedLineIDs)

        let schedule = WidgetTimelineSchedule(snapshot: restored, now: deadline)
        XCTAssertEqual(schedule.entries.map(\.date), [deadline, retry, fetchedAt.addingTimeInterval(86_400)])
        XCTAssertEqual(schedule.entries[1].snapshot?.highSpeedState(for: "A", at: retry), .current(true))
        XCTAssertEqual(schedule.refreshDate, deadline.addingTimeInterval(WidgetTimelineSchedule.refreshInterval))
        XCTAssertEqual(WidgetTimelineSchedule(snapshot: restored, now: retry).entries.count, 2)
    }

    func testHighSpeedRateLimit_KeptAcrossRefreshesAndClearedOnlyForSuccessfulSwitch() throws {
        let payload = highSpeedPayload(at: fetchedAt, enabled: "A", disabled: "B")
        var limited = try XCTUnwrap(WidgetSnapshot(payload: payload))
        limited.recordHighSpeedFailure(for: "A", error: HighSpeedError.tooFrequent, at: fetchedAt)
        limited.recordHighSpeedFailure(for: "B", error: HighSpeedError.tooFrequent, at: deadline)
        let retry = fetchedAt.addingTimeInterval(60)
        for update in [WidgetSnapshot.UsageUpdate.full, .thirtyDays(deadline), .traffic([]), .highSpeed("B", deadline)] {
            let next = try XCTUnwrap(WidgetSnapshot(payload: payload, fallback: limited, update: update))
            XCTAssertEqual(next.highSpeedState(for: "A", at: deadline), .rateLimited(until: retry))
        }
        let changed = try XCTUnwrap(WidgetSnapshot(payload: payload, fallback: limited, update: .highSpeed("A", deadline)))
        XCTAssertEqual(changed.highSpeedState(for: "A", at: deadline), .current(true))
        XCTAssertEqual(changed.highSpeedState(for: "B", at: retry), .rateLimited(until: deadline.addingTimeInterval(60)))
    }

    func testHighSpeedChange_RefreshesOnlyTargetAndKeepsUsageTimestamps() throws {
        var top = traffic(["A", "B"])
        top.serviceInfoList[0].highSpeedEnabled = true
        top.serviceInfoList[1].highSpeedEnabled = false
        let daily = [service("A", [day("2026-01-01", 10)]), service("B", [day("2026-01-01", 22)])]
        var initial = try XCTUnwrap(WidgetSnapshot(payload: fixturePayload(at: fetchedAt, top: top, daily: daily)))
        initial.failedHighSpeedLineIDs = ["A", "B"]
        let changedAt = fetchedAt.addingTimeInterval(600)
        top.serviceInfoList[0].highSpeedEnabled = false
        let changed = try XCTUnwrap(WidgetSnapshot(payload: fixturePayload(at: fetchedAt, top: top, daily: daily),
                                                    fallback: initial, update: .highSpeed("A", changedAt)))
        let restored = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(changed))
        XCTAssertEqual(restored.highSpeedState(for: "A", at: changedAt), .current(false))
        XCTAssertEqual(restored.highSpeedState(for: "B", at: changedAt), .failed)
        XCTAssertEqual(restored.fetchedAt, fetchedAt)
        XCTAssertEqual(restored.historyFetchedAt, fetchedAt)
        XCTAssertEqual(restored.services.map(\.remainingFetchedAt), [fetchedAt, fetchedAt])
        XCTAssertEqual(restored.services.map(\.todayFetchedAt), [fetchedAt, fetchedAt])
        XCTAssertEqual(restored.services.map(\.dailyFetchedAt), [fetchedAt, fetchedAt])
        XCTAssertTrue(restored.canSkipAutomaticRefresh(at: changedAt.addingTimeInterval(59)))
        XCTAssertFalse(restored.canSkipAutomaticRefresh(at: changedAt.addingTimeInterval(60)))
    }

    func testHighSpeedControl_ResolvesLineLabelsSymbolsAndHintsAcrossStates() throws {
        let payload = highSpeedPayload(at: fetchedAt, enabled: "A", disabled: "B")
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))

        let genericPreview = WidgetHighSpeedControl.preview(snapshot: nil, lineID: nil)
        XCTAssertEqual(genericPreview.title, "高速通信")
        XCTAssertFalse(genericPreview.isOn)
        XCTAssertEqual(genericPreview.symbol(for: false), "bolt.fill")

        let linePreview = WidgetHighSpeedControl.preview(snapshot: snapshot, lineID: "B")
        XCTAssertEqual(linePreview.title, "高速通信 · 回線2")
        XCTAssertEqual(linePreview.symbol(for: false), "bolt.fill")

        let loggedOut = WidgetHighSpeedControl(snapshot: snapshot, date: fetchedAt, lineID: "A", hasCredentials: false)
        XCTAssertEqual(loggedOut.title, "高速通信")
        XCTAssertFalse(loggedOut.isOn)
        XCTAssertEqual(loggedOut.valueText(for: false), "要ログイン")
        XCTAssertEqual(loggedOut.symbol(for: false), "simcard")
        XCTAssertEqual(loggedOut.actionHint(for: true), "アプリでログイン")

        let first = WidgetHighSpeedControl(snapshot: snapshot, date: fetchedAt, lineID: nil)
        XCTAssertEqual(first.targetLineID, "A")
        XCTAssertEqual(first.title, "高速通信 · 回線1")
        XCTAssertTrue(first.isOn)
        XCTAssertFalse(first.isRateLimited)
        XCTAssertEqual(first.valueText(for: true), "オン")
        XCTAssertEqual(first.valueText(for: false), "オフ")
        XCTAssertEqual(first.symbol(for: true), "bolt.fill")
        XCTAssertEqual(first.symbol(for: false), "tortoise.fill")
        XCTAssertEqual(first.actionHint(for: true), "高速通信 · 回線1をオンにする")
        XCTAssertEqual(first.actionHint(for: false), "高速通信 · 回線1をオフにする")
        XCTAssertEqual(first.statusText(for: true), "高速通信 · 回線1 オン")

        let second = WidgetHighSpeedControl(snapshot: snapshot, date: fetchedAt, lineID: "B")
        XCTAssertEqual(second.targetLineID, "B")
        XCTAssertEqual(second.title, "高速通信 · 回線2")
        XCTAssertFalse(second.isOn)

        let missing = WidgetHighSpeedControl(snapshot: snapshot, date: fetchedAt, lineID: "missing")
        XCTAssertEqual(missing.targetLineID, "missing")
        XCTAssertEqual(missing.state, .unavailable)
        XCTAssertFalse(missing.isOn)
        XCTAssertEqual(missing.valueText(for: false), "要設定")
        XCTAssertEqual(missing.symbol(for: false), "simcard")

        var limitedSnapshot = snapshot
        limitedSnapshot.recordHighSpeedFailure(for: "A", error: HighSpeedError.tooFrequent, at: fetchedAt)
        let limited = WidgetHighSpeedControl(snapshot: limitedSnapshot, date: deadline, lineID: "A")
        XCTAssertTrue(limited.isRateLimited)
        XCTAssertTrue(limited.isOn)
        XCTAssertEqual(limited.valueText(for: true), "切替制限中")
        XCTAssertEqual(limited.symbol(for: true), "hourglass")

        var failedSnapshot = snapshot
        failedSnapshot.recordHighSpeedFailure(for: "A", error: URLError(.timedOut), at: fetchedAt)
        let failed = WidgetHighSpeedControl(snapshot: failedSnapshot, date: deadline, lineID: "A")
        XCTAssertFalse(failed.isOn)
        XCTAssertEqual(failed.valueText(for: false), "切替エラー")
        XCTAssertEqual(failed.valueText(for: true), "再取得中")
        XCTAssertEqual(failed.symbol(for: false), "exclamationmark.triangle.fill")
        XCTAssertEqual(failed.symbol(for: true), "arrow.clockwise")
        let failedRefreshing = WidgetHighSpeedControl(snapshot: failedSnapshot.updatingRefreshStart(deadline),
                                                      date: deadline.addingTimeInterval(1), lineID: "A")
        XCTAssertFalse(failedRefreshing.isOn)

        let uninitialized = WidgetHighSpeedControl(snapshot: nil, date: fetchedAt, lineID: nil)
        XCTAssertEqual(uninitialized.targetLineID, "")
        XCTAssertEqual(uninitialized.state, .unknown)
        XCTAssertEqual(uninitialized.valueText(for: false), "未取得")
        XCTAssertEqual(uninitialized.valueText(for: true), "取得中")
    }

    func testHighSpeedControlAction_SwitchesOnlyConfirmedOppositeAndRefreshesUnknownStates() throws {
        let payload = highSpeedPayload(at: fetchedAt, enabled: "A", disabled: "B")
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))

        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: false, lineID: "A", snapshot: snapshot,
                                                     hasCredentials: false, at: fetchedAt), .none)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: true, lineID: "", snapshot: nil,
                                                     hasCredentials: true, at: fetchedAt), .refresh)
        let emptyBusy = WidgetSnapshot(fetchedAt: fetchedAt, services: [], refreshStartedAt: fetchedAt)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: true, lineID: "", snapshot: emptyBusy,
                                                     hasCredentials: true, at: deadline), .none)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: false, lineID: "", snapshot: snapshot,
                                                     hasCredentials: true, at: fetchedAt), .none)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: false, lineID: "missing", snapshot: snapshot,
                                                     hasCredentials: true, at: fetchedAt), .none)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: false, lineID: "A", snapshot: snapshot,
                                                     hasCredentials: true, at: fetchedAt),
                       .setHighSpeed(lineID: "A", enabled: false))
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: true, lineID: "A", snapshot: snapshot,
                                                     hasCredentials: true, at: fetchedAt), .none)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: true, lineID: "B", snapshot: snapshot,
                                                     hasCredentials: true, at: fetchedAt),
                       .setHighSpeed(lineID: "B", enabled: true))

        var failed = snapshot
        failed.recordHighSpeedFailure(for: "A", error: URLError(.notConnectedToInternet), at: fetchedAt)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: true, lineID: "A", snapshot: failed,
                                                     hasCredentials: true, at: deadline), .refresh)

        let unknown = try XCTUnwrap(WidgetSnapshot(payload: fixturePayload(at: fetchedAt, top: traffic(["A"]))))
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: true, lineID: "A", snapshot: unknown,
                                                     hasCredentials: true, at: fetchedAt), .refresh)

        var limited = snapshot
        limited.recordHighSpeedFailure(for: "A", error: HighSpeedError.tooFrequent, at: fetchedAt)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: false, lineID: "A", snapshot: limited,
                                                     hasCredentials: true, at: fetchedAt.addingTimeInterval(59)), .none)
        XCTAssertEqual(WidgetHighSpeedControl.action(forNewValue: false, lineID: "A", snapshot: limited,
                                                     hasCredentials: true, at: fetchedAt.addingTimeInterval(60)),
                       .setHighSpeed(lineID: "A", enabled: false))
    }

    func testUsageSamples_KeepPerLineTotalsAndMissingDaysAcrossTokyoMidnight() throws {
        var payload = fixturePayload(
            at: fetchedAt, top: traffic(["A", "B"]),
            daily: [
                service("B", [day("2026-01-01", 0)]),
                service("A", [day("2025-12-25", 999), day("2025-12-26", 0), day("2025-12-27", nil),
                              day("2025-12-28", 9, hasData: false), day("2025-12-29", -1, 2),
                              day("2025-12-30", nil, 8), day("2025-12-31", 10), day("2026-01-01", 100, 2)])
            ],
            monthly: [service("A", [month("2025-08", 999), month("2025-09", 0), month("2025-10", .infinity),
                                    month("2025-12", 2, 0.5), month("2026-01", 1.25)])]
        )
        payload.thirtyDayUsage = [service("A", [day("2025-12-31", 99, 3)])]
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))
        let first = try XCTUnwrap(snapshot.services.first)
        let second = try XCTUnwrap(snapshot.services.last)
        let days = first.samples(endingAt: fetchedAt, daily: true)
        XCTAssertEqual(days.map(\.axisLabel), ["26", "27", "28", "29", "30", "31", "1"])
        XCTAssertEqual(days.map(\.value), [0, nil, nil, nil, 8, 13, 102])
        XCTAssertEqual(first.dailyMB.count, 4)
        XCTAssertEqual(second.dailyMB, ["2026年01月01日": 0])
        let months = first.samples(endingAt: fetchedAt, daily: false)
        XCTAssertEqual(months.map(\.axisLabel), ["9月", "10月", "11月", "12月", "1月"])
        XCTAssertEqual(months.map(\.value), [0, nil, nil, 2.5, 1.25])
        XCTAssertEqual(first.monthlyGB.count, 3)
        XCTAssertTrue(second.monthlyGB.isEmpty)
        let tomorrow = fetchedAt.addingTimeInterval(86_400)
        XCTAssertEqual(first.samples(endingAt: tomorrow.addingTimeInterval(-1), daily: true).last?.value, 102)
        XCTAssertEqual(first.samples(endingAt: tomorrow, daily: true).map(\.value), [nil, nil, nil, 8, 13, 102, nil])
        let data = try JSONEncoder().encode(snapshot)
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: data), snapshot)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("070-0000-0001"))
    }

    func testBills_AggregateLatestSixMonthsAndOmitIncompleteTotals() throws {
        let entries: [(String, Int?)] = [
            ("202601", 0), ("202513", 90), ("202510", 200), ("202507", 70), ("202512", nil),
            ("202508", 50), ("202511", 60), ("202509", 70), ("202510", 30), ("202512", 120)
        ]
        let bills = entries.map { label, amount in
            BillSummaryResponse.BillEntry(billingNumber: nil, month: label, totalAmount: amount, isUnpaid: false)
        }
        let payload = AggregatePayload(fetchedAt: fetchedAt, top: traffic(["A", "B"]), bill: .init(billList: bills),
                                       serviceStatus: .init(serviceInfoList: []), monthlyUsage: [], dailyUsage: [])
        let snapshot = try XCTUnwrap(WidgetSnapshot(payload: payload))
        XCTAssertEqual(snapshot.bills.map(\.axisLabel), ["8月", "9月", "10月", "11月", "12月", "1月"])
        XCTAssertEqual(snapshot.bills.map(\.value), [50, 70, 230, 60, nil, 0])
    }

    func testSchedule_RefreshesInThirtyMinutesAndSeparatesSuccessExpiryFromTokyoMidnight() {
        let now = fetchedAt.addingTimeInterval(1)
        let midnight = fetchedAt.addingTimeInterval(86_400)
        let after = midnight.addingTimeInterval(2)
        let cases: [(WidgetSnapshot?, [Date])] = [
            (nil, [now]), (.init(fetchedAt: fetchedAt, services: []), [now]),
            (cached, [now, midnight]), (cached.updatingSuccessUntil(now.addingTimeInterval(-5)), [now, midnight]),
            (cached.updatingSuccessUntil(now), [now, midnight]), (cached.updatingSuccessUntil(deadline), [now, deadline, midnight]),
            (cached.updatingSuccessUntil(midnight), [now, midnight]),
            (cached.updatingSuccessUntil(after), [now, midnight, after])
        ]
        XCTAssertEqual(WidgetTimelineSchedule.refreshInterval, 30 * 60)
        for (snapshot, dates) in cases {
            let schedule = WidgetTimelineSchedule(snapshot: snapshot, now: now)
            XCTAssertEqual(schedule.entries.map(\.date), dates)
            XCTAssertEqual(schedule.entries.first?.snapshot, snapshot)
            for entry in schedule.entries.dropFirst() {
                XCTAssertEqual(entry.snapshot, entry.date < (snapshot?.successUntil ?? now) ? snapshot : cached)
            }
            XCTAssertEqual(schedule.refreshDate, now.addingTimeInterval(30 * 60))
        }
    }
}
