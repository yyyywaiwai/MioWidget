import XCTest
@testable import IIJFetcher

@MainActor
final class RefreshCoordinatorTests: XCTestCase {
    private typealias Trigger = AppRefreshRequest
    private let coordinator = RefreshCoordinator<Trigger>()

    /// 通信やタイマーに依存せず、実行中の更新を明示的に止める。
    @MainActor private final class Gate {
        let waiting = XCTestExpectation(description: "refresh suspended")
        private var continuation: CheckedContinuation<Void, Never>?

        func wait() async {
            await withCheckedContinuation {
                continuation = $0
                waiting.fulfill()
            }
        }

        func open() { continuation?.resume() }
    }

    /// 操作の開始ではなく、呼び出し元が MainActor 上で run に入るまで待つ。
    private func request(_ trigger: Trigger, operation: @escaping @MainActor () async -> Void) async
        -> Task<Result<Void, Error>, Never> {
        let requested = expectation(description: "request started")
        let task = Task {
            requested.fulfill()
            return await coordinator.run(trigger: trigger, canJoin: trigger.canJoin) {
                await operation()
                return .success(())
            }
        }
        await fulfillment(of: [requested], timeout: 3)
        return task
    }

    func testConcurrentRefresh_JoinsCompatibleWorkAndQueuesOtherTriggers() async throws {
        let enable = Trigger.highSpeed(lineID: "line-1", enabled: true)
        let cases: [(Trigger, Trigger, Bool)] = [
            (.manual, .manual, true), (.manual, .automatic, true), (.manual, .history, false),
            (.automatic, .manual, false), (.history, .automatic, false), (.history, .history, true),
            (enable, enable, true), (enable, .highSpeed(lineID: "line-2", enabled: true), false),
            (enable, .highSpeed(lineID: "line-1", enabled: false), false),
            (enable, .automatic, false), (.automatic, enable, false), (.history, enable, false),
            (.webBilling, .webBilling, true), (.webBilling, .manual, false), (.manual, .webBilling, false),
            (.automatic, .webBilling, false)
        ]
        for (initial, next, joins) in cases {
            let gate = Gate()
            var events: [String] = []
            let first = await request(initial) {
                events.append("start")
                await gate.wait()
                events.append("end")
            }
            await fulfillment(of: [gate.waiting], timeout: 3)
            let second = await request(next) { events.append("second") }
            XCTAssertEqual(events, ["start"], "\(initial) → \(next)")
            gate.open()
            try await first.value.get()
            try await second.value.get()
            XCTAssertEqual(events, joins ? ["start", "end"] : ["start", "end", "second"], "\(initial) → \(next)")
        }
    }

    func testCallerCancellation_DoesNotCancelOwnedRefresh() async throws {
        let gate = Gate()
        let caller = await request(.manual) {
            await gate.wait()
            XCTAssertFalse(Task.isCancelled)
        }
        await fulfillment(of: [gate.waiting], timeout: 3)
        caller.cancel()
        gate.open()
        try await caller.value.get()
    }

    func testPendingHighSpeed_OnlyAffectsTargetLineDuringRequest() {
        let state = AppLoadState.loading(.highSpeed(lineID: "line-1", enabled: false))
        XCTAssertEqual(state.pendingHighSpeed(for: "line-1"), false)
        XCTAssertNil(state.pendingHighSpeed(for: "line-2"))
        XCTAssertTrue(state.isLoading)
        XCTAssertFalse(state.isLoadingHistory)
        for completed in [AppLoadState.ready, .failed("offline")] {
            XCTAssertNil(completed.pendingHighSpeed(for: "line-1"))
            XCTAssertFalse(completed.isLoading)
        }
        XCTAssertTrue(AppLoadState.loading(.history).isLoadingHistory)
    }

    func testSessionReset_InvalidatesQueuedWorkAndPreservesNewTask() async throws {
        let oldGate = Gate(), newGate = Gate()
        let old = await request(.manual) { await oldGate.wait() } // 依存先がキャンセルを無視する場合。
        await fulfillment(of: [oldGate.waiting], timeout: 3)
        let waiting = await request(.history) { XCTFail("Logged-out request ran") }
        coordinator.cancel()
        let fresh = await request(.manual) { await newGate.wait() }
        await fulfillment(of: [newGate.waiting], timeout: 3)
        oldGate.open()
        for result in [await old.value, await waiting.value] {
            XCTAssertThrowsError(try result.get()) { XCTAssertTrue($0 is CancellationError) }
        }
        let joining = await request(.manual) { XCTFail("Old completion cleared new work") }
        newGate.open()
        try await fresh.value.get()
        try await joining.value.get()
    }

    func testSessionReset_BeforeOperationStartsSkipsInvalidatedWork() async throws {
        guard #available(macOS 26.0, *) else {
            throw XCTSkip("A deterministic pre-start cancellation requires Task.immediate")
        }
        var requested = false
        var calls = 0
        // run が所有する MainActor タスクの開始前、最初の中断点でリセットする。
        let invalidated = Task.immediate { @MainActor in
            requested = true
            return await coordinator.run(trigger: .manual, canJoin: { _ in false }) {
                calls += 1
                return .success(())
            }
        }
        XCTAssertTrue(requested)
        XCTAssertEqual(calls, 0)
        coordinator.cancel()
        let result = await invalidated.value
        XCTAssertThrowsError(try result.get()) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(calls, 0)
        try await request(.manual) { calls += 1 }.value.get()
        XCTAssertEqual(calls, 1)
    }

    func testFailure_ReleasesSlotForRetry() async throws {
        let failed = await coordinator.run(trigger: .manual, canJoin: { _ in false }) {
            .failure(CocoaError(.fileReadUnknown))
        }
        XCTAssertThrowsError(try failed.get()) { XCTAssertEqual(($0 as? CocoaError)?.code, .fileReadUnknown) }
        var retried = false
        try await request(.manual) { retried = true }.value.get()
        XCTAssertTrue(retried)
    }
}
