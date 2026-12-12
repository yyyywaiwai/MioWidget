import Foundation
import XCTest
@testable import IIJFetcher

final class GAPIResponseDecodingTests: XCTestCase {
    func testMissingCollections_DecodeToEmptyLists() throws {
        XCTAssertTrue(try decode(#"{"lineInfo":{}}"#, as: GAPILineInfoResponse.self).lineInfo.allLines.isEmpty)
        XCTAssertTrue(try decode(#"{"dataTraffic":{}}"#, as: GAPIDataTrafficResponse.self).dataTraffic.resolvedLines.isEmpty)
        XCTAssertTrue(try decode(#"{"contract":{}}"#, as: GAPIContractResponse.self).contract.allLines.isEmpty)
        XCTAssertTrue(try decode("{}", as: GAPIUsageFeeResponse.self).billingSummary.isEmpty)
        let past: GAPIPastDataTrafficResponse = try decode("{}")
        XCTAssertTrue(past.lastFiveMonthInfo.isEmpty)
        XCTAssertTrue(past.thisMonthDailyInfo.isEmpty)
    }

    func testWireFields_NullCollectionsDefaultWithoutMaskingMalformedData() throws {
        let line: GAPITrafficLine = try decode(#"{"couponValue":null,"expireList":null}"#)
        XCTAssertNil(line.couponValue)
        XCTAssertTrue(line.expireList.isEmpty)
        for json in [#"{"expireList":{}}"#, #"{"expireList":[{"dataUnit":1}]}"#, #"{"lineServiceCode":1}"#] {
            XCTAssertThrowsError(try decode(json, as: GAPITrafficLine.self), json)
        }
    }

    func testNumericFields_AcceptNumbersStringsAndCommaSeparatedAmounts() throws {
        let line: GAPITrafficLine = try decode("""
        {"couponValue":"1,024.5","expireList":[
          {"expireYear":2026,"expireMonth":8,"remainingDataTraffic":"2,048","dataUnit":"MB"}
        ],"thisMonthDataList":{"availableDataTraffic":"7.5","maxDataTraffic":10,
          "couponStatus":"1","regulationStatus":0,"dataShare":"1","usePeriod":31}}
        """)
        XCTAssertEqual(line.couponValue, 1024.5)
        XCTAssertEqual(line.expireList.first?.expireYear, "2026")
        XCTAssertEqual(line.expireList.first?.expireMonth, "8")
        XCTAssertEqual(line.expireList.first?.remainingDataTraffic, 2048)
        XCTAssertEqual(line.thisMonthDataList?.availableDataTraffic, 7.5)
        XCTAssertEqual(line.thisMonthDataList?.maxDataTraffic, 10)
        XCTAssertEqual(line.thisMonthDataList?.couponStatus, 1)
        XCTAssertEqual(line.thisMonthDataList?.regulationStatus, 0)
        XCTAssertEqual(line.thisMonthDataList?.dataShare, 1)
        XCTAssertEqual(line.thisMonthDataList?.usePeriod, "31")
    }

    func testLossyNumericFields_IgnoreUnsupportedValuesWithoutDroppingLine() throws {
        let line: GAPITrafficLine = try decode("""
        {"lineServiceCode":"hdu-fixture","couponValue":"unavailable",
         "expireList":[{"expireYear":{},"remainingDataTraffic":false}],
         "thisMonthDataList":{"availableDataTraffic":[],"couponStatus":"unknown"}}
        """)
        XCTAssertEqual(line.lineServiceCode, "hdu-fixture")
        XCTAssertNil(line.couponValue)
        XCTAssertNil(line.expireList.first?.expireYear)
        XCTAssertNil(line.expireList.first?.remainingDataTraffic)
        XCTAssertNil(line.thisMonthDataList?.availableDataTraffic)
        XCTAssertNil(line.thisMonthDataList?.couponStatus)
    }

    func testNumericStrings_LargeJSONNumbersDoNotOverflowIntegerConversion() throws {
        let fee: GAPIUsageFeeResponse = try decode(#"{"billingTotalAmount":1e100}"#)
        XCTAssertEqual(fee.billingTotalAmount, "1e+100")
        let detail: GAPIBillingDetailItem = try decode(#"{"quantity":1.5}"#)
        XCTAssertEqual(detail.quantity, "1.5")
    }

    func testResolvedLines_DeduplicateByLineAndKeepFirstSource() throws {
        let response: GAPIDataTrafficResponse = try decode("""
        {"dataTraffic":{
          "hdcList":[{"serviceCode":"hdc-fixture","lineServiceCode":"line-1","planName":"first"},{}],
          "hddList":[{"serviceCode":"hdd-fixture","planCode":"shared-plan","lineServiceCodeList":[
            {"lineServiceCode":"line-1","planName":"duplicate"},{"lineServiceCode":"line-2"}]}],
          "mainHdd":[{"serviceCode":"hdd-fixture","lineServiceCodeList":[{"lineServiceCode":"line-2"}]}]
        }}
        """)
        let lines = response.dataTraffic.resolvedLines
        XCTAssertEqual(lines.map(\.id), ["line-1", "line-2"])
        XCTAssertEqual(lines.map(\.planName), ["first", "shared-plan"])
        XCTAssertEqual(lines.map(\.serviceCode), ["hdc-fixture", "hdd-fixture"])
    }

    func testTrafficMapping_ConvertsUnitsAndUsesExpiryFallback() throws {
        let response: GAPIDataTrafficResponse = try decode("""
        {"dataTraffic":{"hdcList":[
          {"lineServiceCode":"mb","thisMonthDataList":{"availableDataTraffic":1536,
            "availableDataTrafficUnit":"MB","maxDataTraffic":1,"maxDataTrafficUnit":"TB"}},
          {"lineServiceCode":"expiry","expireList":[
            {"remainingDataTraffic":1024,"dataUnit":"MB"},
            {"remainingDataTraffic":1048576,"dataUnit":"KB"}]},
          {"lineServiceCode":"coupon","couponValue":3},
          {"lineServiceCode":"invalid","thisMonthDataList":{"availableDataTraffic":-1}}
        ]}}
        """)
        let lines = MyIIJmioPayloadMapper.top(dataTraffic: response).serviceInfoList
        XCTAssertEqual(lines.map(\.remainingDataGB), [1.5, 2, 3, nil])
        XCTAssertEqual(lines.first?.totalCapacity, 1024)
    }

    func testBillMapping_MatchesBillingNumberBeforeMonthAndFormatsAmounts() throws {
        let fees: GAPIUsageFeeResponse = try decode("""
        {"billingSummary":[
          {"billingNo":"first","billingMonth":"2026/08","billingTotalAmount":"100"},
          {"billingNo":"second","billingMonth":"2026/08","billingTotalAmount":"2,200",
            "detailDataList":[{"subTotal":2200,"detailItemList":[
              {"amount":12.5,"unitPrice":2.25,"quantity":2}]}]},
          {"billingNo":"large","detailDataList":[
            {"subTotal":1e30,"detailItemList":[{"amount":1e30,"unitPrice":1e30}]}]}
        ]}
        """)
        func detail(_ number: String, month: String? = nil) throws -> BillDetailResponse {
            let entry = BillSummaryResponse.BillEntry(billingNumber: number, month: month, totalAmount: nil, isUnpaid: nil)
            return try XCTUnwrap(MyIIJmioPayloadMapper.billDetail(entry: entry, usageFee: fees))
        }
        let bill = try detail("second", month: "202608")
        XCTAssertEqual(bill.totalAmount, 2200)
        XCTAssertEqual(bill.monthText, "2026年8月")
        XCTAssertEqual(bill.sections.first?.subtotalText, "2200円")
        XCTAssertEqual(bill.sections.first?.items.first?.amountText, "12.5円")
        XCTAssertEqual(bill.sections.first?.items.first?.unitPriceText, "2.25円")

        let large = try XCTUnwrap(detail("large").sections.first)
        XCTAssertTrue(try XCTUnwrap(large.subtotalText).hasSuffix("円"))
        XCTAssertTrue(try XCTUnwrap(large.items.first?.amountText).hasSuffix("円"))
    }
}
