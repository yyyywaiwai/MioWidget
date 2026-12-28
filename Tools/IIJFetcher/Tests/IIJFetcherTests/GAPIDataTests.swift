import Foundation
import XCTest
@testable import IIJFetcher

final class GAPIDataTests: XCTestCase {
    private let calendar = UsageDateLabel.calendar

    private func gapiPayload() throws -> AggregatePayload {
        func decode<T: Decodable>(_ name: String) throws -> T {
            try JSONDecoder().decode(T.self, from: gapiFixture(name))
        }
        let traffic: GAPIDataTrafficResponse = try decode("dataTraffic")
        let lines = traffic.dataTraffic.resolvedLines
        let past = try ["hdc", "hdd"].map { suffix -> GAPIPastTrafficResult in
            let response: GAPIPastDataTrafficResponse = try decode("pastDataTraffic-" + suffix)
            let line = try XCTUnwrap(lines.first { $0.serviceCode == response.serviceCode })
            return GAPIPastTrafficResult(line: line, response: response)
        }
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 6)))
        return try MyIIJmioPayloadMapper.aggregatePayload(lineInfo: decode("lineInfo"), dataTraffic: traffic,
            contract: decode("contract"), usageFee: decode("usageFee"), pastTraffic: past, now: now, calendar: calendar)
    }

    func testAggregate_PreservesLineDataAndShortcutFormat() throws {
        let payload = try gapiPayload()
        XCTAssertEqual(payload.top.serviceInfoList.map(\.id), ["hdu00000001", "hdu00000002"])
        XCTAssertEqual(payload.top.serviceInfoList.first?.remainingDataGB, 7.5)
        XCTAssertEqual(payload.monthlyUsage.first?.lineID, "hdu00000001")
        XCTAssertFalse(payload.billDetails.isEmpty)
        XCTAssertEqual(payload.serviceStatus.serviceInfoList.map(\.id), ["hdu00000001", "hdu00000002"])
        XCTAssertEqual(payload.serviceStatus.serviceInfoList.first?.simInfoList?.first?.status, "利用中")
        XCTAssertEqual(payload.dailyUsage.first?.entries.first { $0.dateLabel == "2026年08月01日" }?.lowSpeedMB, 5)
        // ショートカットの出力は辞書へ変換でき、日付はISO 8601、数値は数値のまま返す。
        let shortcutJSON = try XCTUnwrap(DebugPrettyFormatter.prettyJSONString(payload))
        let shortcutData = Data(shortcutJSON.utf8)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: shortcutData) as? [String: Any])
        let top = try XCTUnwrap(object["top"] as? [String: Any])
        let lines = try XCTUnwrap(top["serviceInfoList"] as? [[String: Any]])
        XCTAssertEqual(lines.first?["remainingDataGB"] as? Double, 7.5)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let restored = try decoder.decode(AggregatePayload.self, from: shortcutData)
        XCTAssertEqual(restored.fetchedAt, payload.fetchedAt)
        XCTAssertEqual(restored.dailyUsage, payload.dailyUsage)
        XCTAssertEqual(restored.monthlyUsage, payload.monthlyUsage)
        XCTAssertNil(restored.thirtyDayUsage)
        XCTAssertEqual(restored.dailyUsageWithHistory, payload.dailyUsage)
        for key in ["password", "accessToken", "refreshToken", "credentials", "couponData", "sequenceNo",
                    "hdoCode", "highSpeedText", "billNoList", "jmbNumberChangePossible"] {
            XCTAssertFalse(shortcutJSON.contains("\"\(key)\""))
        }
        // 旧キャッシュの欠損フィールドを既定値で受け入れない。
        object.removeValue(forKey: "historyFetchedAt")
        XCTAssertThrowsError(try decoder.decode(AggregatePayload.self,
            from: JSONSerialization.data(withJSONObject: object)))
    }

    func testDailyTable_PreservesMissingRowsAndConvertsUnits() throws {
        let parser = DataUsageHTMLParser(html: """
        <form><input name="hdoCode" value="incomplete"></form>
        <form><INPUT id='hdoCode' value='L1'><input value='fixture' name='_csrf'></form>
        <div class="viewdata"><div class="viewdata-title">回線📱<br />A&amp;B<br>プラン</div>
        <table class="viewdatatbl">
        <tr class="viewdata-header"><th>日付</th><th>高速</th><th>低速</th></tr>
        <tr><th>2026/1/3</th><td>1.5 gb</td><td>1,024&nbsp;MB</td></tr>
        <tr><td>2026/1/2</td><td>-2MB</td><td>NaN</td></tr>
        <tr><td>2026/1/1</td><td class="viewdata-detail-cell-none" colspan="2"> 集計中 </td></tr>
        </table></div>
        """)
        let forms = parser.extractLandingPageForms().forms
        XCTAssertEqual(forms.map(\.hdoCode), ["L1"])
        XCTAssertEqual(forms.first?.csrfToken, "fixture")
        let service = try XCTUnwrap(parser.parseDailyService(hdoCode: "L1"))
        XCTAssertEqual(service.titlePrimary, "回線📱")
        XCTAssertEqual(service.titleDetail, "A&B / プラン")
        XCTAssertEqual(service.entries.map(\.hasData), [true, true, false])
        XCTAssertEqual(service.entries.map(\.total), [2560, 0, 0])
        XCTAssertEqual(service.entries.first?.highSpeedText, "1536.0MB")
        XCTAssertEqual(service.entries.last?.id, "2026年01月01日")
        XCTAssertEqual(service.entries.last?.note, "集計中")
    }

    func testDailyHistory_MergesMissingValuesWithoutReplacingCurrentUsage() throws {
        var payload = try gapiPayload()
        let parser = DataUsageHTMLParser(html: """
        <div class="viewdata"><div class="viewdata-title">070-0000-0001<br>ギガプラン</div>
        <table class="viewdatatbl"><tr><td>2026年7月31日（金）</td><td>1GB</td><td>2MB</td></tr>
        <tr><td>2026年8月1日（土）</td><td>50MB</td><td>3MB</td></tr></table></div>
        """)
        let table = try XCTUnwrap(parser.parseDailyService(hdoCode: "hdu00000001"))
        let normalized = try DailyUsageMerger.match(history: [table], lines: payload.top.serviceInfoList)
        let current = payload.dailyUsage
        payload.thirtyDayUsage = normalized
        let merged = DailyUsageMerger.merge(history: normalized, current: current)
        let entries = try XCTUnwrap(merged.first).entries
        XCTAssertEqual(entries.first { $0.id == "2026年07月31日" }?.highSpeedMB, 1024)
        XCTAssertEqual(entries.first { $0.id == "2026年08月01日" }?.highSpeedMB, 100)
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        XCTAssertEqual(payload.dailyUsage, current)
        XCTAssertEqual(payload.dailyUsageWithHistory, merged)
        let restored = try JSONDecoder().decode(AggregatePayload.self, from: JSONEncoder().encode(payload))
        XCTAssertEqual(restored.thirtyDayUsage, normalized)
        XCTAssertEqual(restored.dailyUsageWithHistory, merged)

        payload.thirtyDayUsage = [service(table.id, [day("2026年7月31日", 2048, 4)])]
        XCTAssertEqual(payload.dailyUsageWithHistory.first?.entries.first { $0.id == "2026年07月31日" }?.highSpeedMB, 2048)
        XCTAssertThrowsError(try DailyUsageMerger.match(history: [table], lines: []))
        // 高速と低速は独立して補完し、実測 0 を欠測と混同しない。
        let label = "2026年8月1日"
        for (reading, expected) in [
            (day(label, nil, hasData: false), day(label, 50, 3)),
            (day(label, 0), day(label, 0, 3)),
            (day(label, nil, 0), day(label, 50, 0))
        ] {
            let filled = DailyUsageMerger.merge(history: normalized, current: [service(table.id, [reading])])
            XCTAssertEqual(filled.first?.entries.first, expected)
        }
    }

    func testRecentUsage_DoesNotAttributeUndatedTrafficToFirstDay() throws {
        let traffic = try JSONDecoder().decode(GAPIDataTrafficResponse.self, from: gapiFixture("dataTraffic"))
        let line = try XCTUnwrap(traffic.dataTraffic.resolvedLines.last)
        let past: GAPIPastDataTrafficResponse = try decode("""
        {"thisMonthDailyInfo":[{"dataTraffic":"150"},{"date":"?","dataTraffic":"151"},{"date":"2","dataTraffic":"3"}]}
        """)
        let usage = MyIIJmioPayloadMapper.mergeRecentUsage([.init(line: line, response: past)], dataTraffic: traffic)
        XCTAssertEqual(usage.last?.entries.map(\.highSpeedMB), [3])
    }

    func testRecentUsage_RollsDecemberIntoPreviousYear() throws {
        let nextYear = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        let recentDecember: GAPIDataTrafficResponse = try decode("""
        {"dataTraffic":{"hdcList":[{"serviceCode":"hdc1","lineServiceCode":"hdu1",
        "lastSevenDaysDataList":{"lastSevenDaysDataHighUnit":"GB","dailyDataList":[
        {"month":"12","date":"31","high":"1"}]}}]}}
        """)
        let rollover = MyIIJmioPayloadMapper.mergeRecentUsage([], dataTraffic: recentDecember,
                                                             now: nextYear, calendar: calendar)
        XCTAssertEqual(rollover.first?.entries.first?.dateLabel, "2026年12月31日")
        XCTAssertEqual(rollover.first?.entries.first?.highSpeedMB, 1024)
    }
}
