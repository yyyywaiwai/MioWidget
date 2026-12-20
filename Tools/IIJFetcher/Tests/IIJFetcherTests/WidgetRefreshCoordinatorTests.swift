import XCTest
@testable import IIJFetcher

final class WidgetRefreshCoordinatorTests: XCTestCase {
    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var instant = ContinuousClock.now
        var now: ContinuousClock.Instant { lock.withLock { instant } }
        func advance(_ interval: Duration) { lock.withLock { instant += interval } }
    }

    func testConcurrentWidgets_JoinAndWaitEvenIfFirstCallerCancels() async {
        let coordinator = WidgetRefreshCoordinator()
        let gate = AsyncStream.makeStream(of: Void.self)
        let started = expectation(description: "refresh started")
        let secondEntered = expectation(description: "second widget entered")
        let completed = expectation(description: "snapshot saved")
        let returned = expectation(description: "second widget resumed")

        let first = Task {
            await coordinator.refreshIfNeeded {
                started.fulfill()
                for await _ in gate.stream {}
                XCTAssertFalse(Task.isCancelled)
                completed.fulfill()
            }
        }
        await fulfillment(of: [started], timeout: 3)
        let second = Task {
            await coordinator.joinExistingRefresh(secondEntered)
            returned.fulfill()
        }
        await fulfillment(of: [secondEntered], timeout: 3)
        first.cancel()
        gate.continuation.finish()
        await fulfillment(of: [completed, returned], timeout: 3, enforceOrder: true)
        await first.value
        await second.value

        let next = expectation(description: "next refresh allowed")
        await coordinator.refreshIfNeeded { next.fulfill() }
        await fulfillment(of: [next], timeout: 3)
    }

    func testHighSpeedChange_WaitsForAutomaticRefreshWithoutResettingFailureCooldown() async {
        let clock = Clock()
        let coordinator = WidgetRefreshCoordinator(now: { clock.now })
        let gate = AsyncStream.makeStream(of: Void.self)
        let started = expectation(description: "automatic refresh started")
        let entered = expectation(description: "high speed action entered")
        let finished = expectation(description: "automatic refresh finished")
        let resumed = expectation(description: "high speed action resumed")

        let refresh = Task {
            await coordinator.refreshIfNeeded {
                started.fulfill()
                for await _ in gate.stream {}
                finished.fulfill()
                throw URLError(.timedOut)
            }
        }
        await fulfillment(of: [started], timeout: 3)
        let action = Task {
            await coordinator.waitBeforeHighSpeedChange(entered)
            resumed.fulfill()
        }
        await fulfillment(of: [entered], timeout: 3)
        gate.continuation.finish()
        await fulfillment(of: [finished, resumed], timeout: 3, enforceOrder: true)
        await refresh.value
        await action.value

        await coordinator.waitForAutomaticRefresh()
        await coordinator.refreshIfNeeded { XCTFail("waiting must not reset the retry delay") }
    }

    func testFailure_SuppressesRetriesForFifteenSecondsFromCompletion() async {
        let clock = Clock()
        let coordinator = WidgetRefreshCoordinator(now: { clock.now })
        await coordinator.refreshIfNeeded {
            clock.advance(.seconds(40))
            throw URLError(.timedOut)
        }
        await coordinator.refreshIfNeeded { XCTFail("immediate retry") }
        clock.advance(.seconds(14))
        await coordinator.refreshIfNeeded { XCTFail("early retry") }
        clock.advance(.seconds(1))
        let retry = expectation(description: "retry after cooldown")
        await coordinator.refreshIfNeeded { retry.fulfill() }
        await fulfillment(of: [retry], timeout: 3)
    }

    func testManualFailure_TimelineReloadDoesNotTriggerAnotherRequest() async {
        let coordinator = WidgetRefreshCoordinator()
        await coordinator.postponeAutomaticRetry()
        await coordinator.refreshIfNeeded { XCTFail("retry after failed manual refresh") }
    }
}

private extension WidgetRefreshCoordinator {
    /// 同じ actor に入ってから合図し、最初の取得を再開する前に合流させる。
    func joinExistingRefresh(_ entered: XCTestExpectation) async {
        entered.fulfill()
        await refreshIfNeeded { XCTFail("duplicate automatic refresh") }
    }

    func waitBeforeHighSpeedChange(_ entered: XCTestExpectation) async {
        entered.fulfill()
        await waitForAutomaticRefresh()
    }
}
