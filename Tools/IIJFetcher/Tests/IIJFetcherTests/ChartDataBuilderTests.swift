import Foundation
import XCTest
@testable import IIJFetcher

final class ChartDataBuilderTests: XCTestCase {
    func testWarningIDs_usesIndividualLinesAndPositiveThresholds() {
        let settings = UsageAlertSettings(isEnabled: true, monthlyThresholdMB: 1024, dailyThresholdMB: 1000)
        let lines = [
            service("first", [day("2026-10-01", 600), day("2026-10-02", 995, 6)]),
            service("second", [day("2026-10-01", 600), day("2026-10-03", 1200, hasData: false)])
        ]
        XCTAssertEqual(UsageChartDefault.daily.warningIDs(in: lines, settings: settings), ["2026年10月02日"])
        let monthly = [service("line", [month("2026-08", 1), month("2026-09", 1, 0.01)])]
        XCTAssertEqual(UsageChartDefault.monthly.warningIDs(in: monthly, settings: settings), ["2026年09月"])
        let disabled = UsageAlertSettings(isEnabled: true, monthlyThresholdMB: 0, dailyThresholdMB: -1)
        XCTAssertTrue(UsageChartDefault.monthly.warningIDs(in: monthly, settings: disabled).isEmpty)
        XCTAssertTrue(UsageChartDefault.daily.warningIDs(in: lines, settings: disabled).isEmpty)
    }

    func testDisplayedAmount_matchesSpeedSelectionAndPreservesMissingValues() {
        let combined = month("2026-10", 1.5, 0.25)
        XCTAssertEqual(combined.displayedAmount(showsLowSpeed: false), 1.5)
        XCTAssertEqual(combined.displayedAmount(showsLowSpeed: true), 1.75)

        let lowOnly = day("2026-10-01", nil, 42)
        XCTAssertNil(lowOnly.displayedAmount(showsLowSpeed: false))
        XCTAssertEqual(lowOnly.displayedAmount(showsLowSpeed: true), 42)
        XCTAssertEqual(day("2026-10-02", 0).displayedAmount(showsLowSpeed: true), 0)
        XCTAssertNil(day("2026-10-03", nil).displayedAmount(showsLowSpeed: true))
        XCTAssertNil(day("2026-10-04", 1, 2, hasData: false).displayedAmount(showsLowSpeed: true))
    }

    func testMonthlyAggregation_sumsLinesAndIgnoresUnavailableValues() {
        let points = monthlyChartPoints(from: [
            service("first", [month("2026-10", 1.5, 0.5), month("2026-09", nil, 0.25),
                              month("2026-08", 100, 100, hasData: false)]),
            service("second", [month("2026年10月", 2), month("2026年09月", nil)]),
        ])
        XCTAssertEqual(points.map(\.displayLabel), ["8月", "9月", "10月"])
        XCTAssertEqual(points.map(\.value), [0, 0.25, 4])
        XCTAssertEqual(points.map(\.id), ["2026年08月", "2026年09月", "2026年10月"])
        XCTAssertNotNil(points.last?.date)
    }

    func testDailyAggregation_preservesMegabytesAndUnavailableDays() {
        let points = dailyChartPoints(from: [
            service("first", [day("2026-10-03", 300, 20), day("2026-10-02", 999, hasData: false)]),
            service("second", [day("2026年10月03日", 80), day("2026-10-01", nil, 5)]),
        ])
        XCTAssertEqual(points.map(\.displayLabel), ["10/1", "10/2", "10/3"])
        XCTAssertEqual(points.map(\.value), [5, 0, 400])
    }

    func testHistory_keepsLatestFourteenMonthsAndBillsButAllDays() {
        let offsets = (0..<16).reversed()
        let months = offsets.map { month(String(format: "%04d-%02d", 2025 + $0 / 12, $0 % 12 + 1), Double($0)) }
        let monthly = monthlyChartPoints(from: [service("line", months)])
        XCTAssertEqual(monthly.map(\.value), (2..<16).map(Double.init))
        XCTAssertEqual(monthly.map(\.sortKey), monthly.map(\.sortKey).sorted())

        let bill = BillSummaryResponse(billList: offsets.map { offset in
            .init(billingNumber: "bill-\(offset)", month: String(format: "%04d%02d", 2025 + offset / 12, offset % 12 + 1),
                  totalAmount: offset * 100, isUnpaid: offset == 15)
        })
        let points = billingChartPoints(from: bill)
        XCTAssertEqual(points.map(\.id), (2..<16).map { "bill-\($0)" })
        XCTAssertEqual(points.map(\.value), (2..<16).map { Double($0 * 100) })
        XCTAssertEqual(points.filter(\.isUnpaid).map(\.id), ["bill-15"])
        XCTAssertEqual(bill.latestEntry?.billingNumber, "bill-15")
        XCTAssertEqual(points.last.map(billingAxisLabel), "4月")

        let days = (1...31).reversed().map { day(String(format: "2026-10-%02d", $0), Double($0)) }
        let daily = dailyChartPoints(from: [service("line", days)])
        XCTAssertEqual(daily.map(\.value), (1...31).map(Double.init))
    }

    func testDateLabels_acceptCompactDatesAndKeepUnparseableLabels() throws {
        let monthly = monthlyChartPoints(from: [service("line", [month("202610", 1)])])
        XCTAssertEqual(monthly.first?.displayLabel, "10月")
        for label in ["20261013", "10/13/2026", "10/13"] {
            let daily = dailyChartPoints(from: [service("line", [day(label, 1)])])
            XCTAssertEqual(daily.first?.displayLabel, "10/13", label)
        }
        let pending = day("集計待ち", nil, hasData: false)
        let point = try XCTUnwrap(dailyChartPoints(from: [service("line", [pending])]).first)
        XCTAssertEqual(point, UsageChartPoint(rawKey: "集計待ち", displayLabel: "集計待ち", value: 0, date: nil))
        XCTAssertEqual(point.id, "集計待ち")
        XCTAssertEqual(point.sortKey, 0)
    }

    func testMissingData_emptySourcesAndBillFallbacks() throws {
        XCTAssertTrue(monthlyChartPoints(from: []).isEmpty)
        XCTAssertTrue(dailyChartPoints(from: []).isEmpty)
        XCTAssertTrue(billingChartPoints(from: .init(billList: [])).isEmpty)

        let entry = BillSummaryResponse.BillEntry(billingNumber: nil, month: nil, totalAmount: nil, isUnpaid: nil)
        let point = try XCTUnwrap(billingChartPoints(from: .init(billList: [entry])).first)
        XCTAssertEqual(point.id, "unknown")
        XCTAssertEqual(point.value, 0)
        XCTAssertFalse(point.isUnpaid)
        XCTAssertNil(point.date)
        XCTAssertEqual(billingAxisLabel(for: point), "-")
        XCTAssertEqual(entry.plainAmountText, "-")
    }
}
