import XCTest
@testable import IIJFetcher

final class DisplayPreferencesTests: XCTestCase {
    func testWidgetHighSpeedToggle_DefaultsOffAndPreservesLegacyPreferences() throws {
        XCTAssertFalse(DisplayPreferences.default.showsWidgetHighSpeedToggle)
        var preferences: DisplayPreferences = try decode(
            #"{"homeLineID":"B","defaultUsageChart":"daily","showsBillingChart":true,"hidePhoneOnScreenshot":false}"#
        )
        XCTAssertFalse(preferences.showsWidgetHighSpeedToggle)
        XCTAssertEqual(preferences.homeLineID, "B")
        XCTAssertEqual(preferences.defaultUsageChart, .daily)
        XCTAssertTrue(preferences.showsBillingChart)
        XCTAssertFalse(preferences.hidePhoneOnScreenshot)

        for visible in [true, false] {
            preferences.showsWidgetHighSpeedToggle = visible
            let data = try JSONEncoder().encode(preferences)
            XCTAssertEqual(try JSONDecoder().decode(DisplayPreferences.self, from: data), preferences)
        }
    }

    func testWidgetHighSpeedVisibility_PerWidgetChoiceOverridesAppSetting() {
        for setting in [false, true] {
            for selection in [nil, "アプリ設定を使用", "unknown"] {
                XCTAssertEqual(WidgetHighSpeedVisibility(selection: selection).resolve(appSetting: setting), setting)
            }
            XCTAssertTrue(WidgetHighSpeedVisibility(selection: "表示").resolve(appSetting: setting))
            XCTAssertFalse(WidgetHighSpeedVisibility(selection: "非表示").resolve(appSetting: setting))
        }
    }

    func testHomeLineSelection_LegacyPreferencesShowAllAndChoiceRoundTrips() throws {
        var preferences: DisplayPreferences = try decode(#"{"defaultUsageChart":"daily"}"#)
        let lines = traffic(["A", "B"]).serviceInfoList
        XCTAssertNil(preferences.homeLineID)
        XCTAssertEqual(preferences.defaultUsageChart, .daily)
        XCTAssertEqual(preferences.homeLines(from: lines).map(\.id), ["A", "B"])

        preferences.homeLineID = "B"
        let data = try JSONEncoder().encode(preferences)
        XCTAssertEqual(try JSONDecoder().decode(DisplayPreferences.self, from: data), preferences)
    }

    func testHomeLineSelection_MatchesCardsAndChartsByIDWithoutBorrowingHistory() {
        var preferences = DisplayPreferences(homeLineID: "B")
        let reordered = traffic(["B", "A"])
        preferences.reconcileHomeLine(with: reordered)
        XCTAssertEqual(preferences.homeLines(from: reordered.serviceInfoList).map(\.id), ["B"])
        let daily = [service("A", [day("2026年10月01日", 90)]), service("B", [day("2026年10月01日", 10)])]
        let monthly = [service("A", [month("2026年10月", 2)])]
        XCTAssertEqual(preferences.homeLines(from: daily).map(\.id), ["B"])
        XCTAssertTrue(preferences.homeLines(from: monthly).isEmpty)
    }

    func testHomeLineSelection_RemovalOrLogoutClearsOnlyTheLineFilter() {
        for top in [traffic(["A", "C"]), traffic(["A"]), traffic([]), nil] {
            var preferences = DisplayPreferences(homeLineID: "B", showsBillingChart: true)
            preferences.reconcileHomeLine(with: top)
            XCTAssertNil(preferences.homeLineID)
            XCTAssertTrue(preferences.showsBillingChart)
        }
    }
}
