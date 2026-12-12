import Foundation

enum UsageChartDefault: String, Codable, CaseIterable { case monthly, daily }

struct DisplayPreferences: Codable, Equatable {
    var defaultUsageChart: UsageChartDefault = .monthly
    var showsLowSpeedUsage = false
    var showsBillingChart = false
    var hidePhoneOnScreenshot = true

    static let store = DefaultsStore<Self>("display.preferences.v1")
    static let `default` = DisplayPreferences()
}

extension DisplayPreferences {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        defaultUsageChart = try values.decodeIfPresent(UsageChartDefault.self, forKey: .defaultUsageChart) ?? defaultUsageChart
        showsLowSpeedUsage = try values.decodeIfPresent(Bool.self, forKey: .showsLowSpeedUsage) ?? showsLowSpeedUsage
        showsBillingChart = try values.decodeIfPresent(Bool.self, forKey: .showsBillingChart) ?? showsBillingChart
        hidePhoneOnScreenshot = try values.decodeIfPresent(Bool.self, forKey: .hidePhoneOnScreenshot) ?? hidePhoneOnScreenshot
    }
}
