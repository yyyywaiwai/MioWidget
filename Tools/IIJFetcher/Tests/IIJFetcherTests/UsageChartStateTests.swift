import XCTest
@testable import IIJFetcher

final class UsageChartStateTests: XCTestCase {
    private var state = UsageChartState()

    private func point(_ index: Int, value: Double? = nil) -> UsageChartPoint {
        .init(rawKey: "\(index)", displayLabel: "\(index)", value: value ?? Double(index), date: nil)
    }

    private func points(_ count: Int) -> [UsageChartPoint] { (0..<count).map { point($0) } }

    func testRebuild_selectsLatestWhenResizedAndClearsWhenEmpty() {
        let data = points(14)
        for count in [7, 14] {
            state.rebuild(points: data, displayCount: count)
            XCTAssertEqual(state.points.map(\.id), ((14 - count)..<14).map(String.init))
            XCTAssertEqual(state.indexedPoints.map(\.index), Array(0..<count))
            XCTAssertEqual(state.indexedPoints.map(\.id), state.points.map(\.id))
            XCTAssertEqual(state.axisPositions, (0..<count).map(Double.init))
            XCTAssertEqual(state.displayCount, count)
            XCTAssertEqual(state.selectedIndex, count - 1)
            XCTAssertEqual(state.selectedPoint?.id, "13")
            state.selectedIndex = 0
        }
        state.rebuild(points: [], displayCount: 7)
        XCTAssertTrue(state.points.isEmpty)
        XCTAssertTrue(state.indexedPoints.isEmpty)
        XCTAssertNil(state.selectedIndex)
        XCTAssertNil(state.selectedPoint)
        XCTAssertNil(state.index(for: 0))
    }

    func testRebuild_onlyVisibleChangesResetSelectionAndAnimation() {
        var data = points(10)
        let original = data[3]
        state.rebuild(points: data, displayCount: 7)
        state.selectedIndex = 2
        let token = state.animationToken
        let edits: [(Int?, Bool)] = [(nil, false), (0, false), (3, true)]
        for (index, shouldReset) in edits {
            if let index { data[index] = point(index, value: 100) }
            state.rebuild(points: data, displayCount: 7)
            XCTAssertEqual(state.selectedIndex, shouldReset ? 6 : 2)
            XCTAssertEqual(state.animationToken != token, shouldReset)
        }
        XCTAssertEqual(state.yMaxValue, 108, accuracy: 0.001)
        XCTAssertEqual(data[3].id, original.id)
        XCTAssertNotEqual(data[3], original)
        XCTAssertEqual(data[3].sortKey, 3)
    }

    func testSelection_roundsClampsAndIgnoresNonfiniteInput() {
        state.rebuild(points: points(7), displayCount: 7)
        for (x, expected) in [(-100.0, 0), (0.49, 0), (0.5, 1), (3.2, 3), (100, 6)] {
            state.selectedX = x
            XCTAssertEqual(state.selectedIndex, expected, "x=\(x)")
            XCTAssertEqual(state.selectedX, Double(expected))
        }
        for x in [Double.nan, .infinity] {
            XCTAssertNil(state.index(for: x))
            state.selectedX = x
            XCTAssertEqual(state.selectedIndex, 6)
        }
        state.selectedX = nil
        XCTAssertNil(state.selectedIndex)
        for invalid in [-1, 7] {
            state.selectedIndex = invalid
            XCTAssertNil(state.selectedPoint)
        }
    }

    func testMetrics_preserveDomainPaddingAndWidthLimits() {
        for (count, upper) in [(-1, 0.5), (0, 0.5), (1, 0.5), (7, 6.5)] {
            XCTAssertEqual(discreteDomain(forCount: count), -0.5...upper)
        }
        XCTAssertEqual(state.barWidth, 20)
        for (count, width, maximum) in [(14, 260.0 / 14, 13 * 1.08), (100, 4, 99 * 1.08), (1, 20, 1)] {
            state.rebuild(points: points(count), displayCount: count)
            XCTAssertEqual(state.barWidth, width, accuracy: 0.001)
            XCTAssertEqual(state.yMaxValue, maximum, accuracy: 0.001)
        }
    }
}
