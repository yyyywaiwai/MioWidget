import Foundation
import XCTest
@testable import IIJFetcher

final class WebBillingTests: XCTestCase {
    func testSummary_PreservesAllMonthsAndNumbersWithoutCountingDuplicates() throws {
        let older = (2...12).map { month in
            #"{"month":"2025-\#(month)","billNoList":["old-\#(month)"],"totalAmount":1000}"#
        }
        let json = """
        {"billList":[
          \(older.joined(separator: ",")),
          {"month":"2026/1","billNoList":["001"," 002 ","001"," "],"totalAmount":2200,"isUnpaid":true},
          {"month":"202601","billNoList":["001","002"],"totalAmount":2200,"isUnpaid":true}
        ]}
        """
        let summary = try WebBilling.summary(from: Data(json.utf8))
        XCTAssertEqual(summary.billList.count, 12)
        let first = try XCTUnwrap(summary.billList.first)
        XCTAssertEqual(first.month, "202601")
        XCTAssertEqual(first.billNoList, ["001", "002"])
        XCTAssertNil(first.billingNumber)
        XCTAssertEqual(first.totalAmount, 2200)
        XCTAssertEqual(first.isUnpaid, true)
        XCTAssertEqual(summary.billList.last?.month, "202502")
        let restored = try JSONDecoder().decode(BillSummaryResponse.self, from: JSONEncoder().encode(summary))
        XCTAssertEqual(restored.billList, summary.billList)
    }

    func testSummary_SkipsUnusableRowsAndDistinguishesEmptyListFromInvalidResponse() throws {
        let json = """
        {"billList":[
          {"month":"202613","billNoList":["bad"]},
          {"month":"202601","billNoList":[]},
          {"month":"202601","billNoList":["01"],"totalAmount":0}
        ]}
        """
        let summary = try WebBilling.summary(from: Data(json.utf8))
        XCTAssertEqual(summary.billList.map(\.month), ["202601"])
        XCTAssertEqual(summary.billList.first?.totalAmount, 0)
        XCTAssertTrue(try WebBilling.summary(from: Data(#"{"billList":[]}"#.utf8)).billList.isEmpty)
        for invalid in ["{}", "<html>ログイン</html>", #"{"billList":[{"month":"202601"}]}"#] {
            XCTAssertThrowsError(try WebBilling.summary(from: Data(invalid.utf8))) { error in
                guard case MemberSiteError.invalidResponse = error else { return XCTFail("\(error)") }
            }
        }
    }

    func testDetail_ParsesTaxRowsAndPlanItemsWithOptionalColumns() throws {
        let html = """
        <div class="bill-detail-top">2026年1月分<br>請求金額</div>
        <span class='bill-detail-price-num'>&yen;2,200</span>
        <table class="bill-detail-tax">
            <tr><th>10%対象</th><td>2,000円</td><th>消費税</th><td>200円</td></tr>
            <tr><th>非課税</th><td>0円</td></tr>
        </table>
        <table class="wide bill-detail-table">
            <tr class="bill-detail-table-plan"><th colspan="4">回線A</th></tr>
            <tr class="bill-detail-table-label"><th>内容</th><th>数量</th><th>単価</th><th>金額</th></tr>
            <tr><td>基本料金<BR/><span>データ&amp;音声</span></td><td>1</td><td>1,500円</td><td>1,500円</td></tr>
            <tr class="bill-detail-table-total"><td>小計</td><td class="bill-detail-table-r-sum">1,500円</td></tr>
            <tr><th class="bill-detail-table-plan">回線B</th></tr>
            <tr><td>オプション</td><td>&nbsp;</td><td></td><td>500円</td></tr>
        </table>
        """
        let detail = try WebBilling.detail(from: Data(html.utf8))
        XCTAssertEqual(detail.monthText, "2026年1月分")
        XCTAssertEqual(detail.totalAmount, 2200)
        XCTAssertEqual(detail.totalAmountText, "¥2,200")
        XCTAssertEqual(detail.taxBreakdowns.map(\.label), ["10%対象", "非課税"])
        XCTAssertEqual(detail.taxBreakdowns.first?.amountText, "2,000円")
        XCTAssertEqual(detail.taxBreakdowns.first?.taxLabel, "消費税")
        XCTAssertEqual(detail.taxBreakdowns.first?.taxAmountText, "200円")
        XCTAssertNil(detail.taxBreakdowns.last?.taxAmountText)
        XCTAssertEqual(detail.sections.map(\.title), ["回線A", "回線B"])
        XCTAssertEqual(detail.sections.map(\.subtotalText), ["1,500円", nil])
        let items = detail.sections.flatMap(\.items)
        XCTAssertEqual(items.map(\.title), ["基本料金", "オプション"])
        XCTAssertEqual(items.first?.detail, "データ&音声")
        XCTAssertEqual(items.first?.quantityText, "1")
        XCTAssertEqual(items.first?.unitPriceText, "1,500円")
        XCTAssertEqual(items.last?.amountText, "500円")
        XCTAssertNil(items.last?.quantityText)
        XCTAssertNil(items.last?.unitPriceText)
    }

    func testDetail_RejectsMissingSectionsAndErrorPages() {
        let incomplete = """
        <div class="bill-detail-top">2026年1月分</div>
        <div class="bill-detail-price-num">100円</div>
        <table class="bill-detail-table"><tr class="bill-detail-table-plan"><th>回線</th></tr></table>
        """
        for invalid in ["<html>ログイン</html>", "システムエラー", incomplete] {
            XCTAssertThrowsError(try WebBilling.detail(from: Data(invalid.utf8))) { error in
                guard case MemberSiteError.invalidResponse = error else { return XCTFail("\(error)") }
            }
        }
    }
}
