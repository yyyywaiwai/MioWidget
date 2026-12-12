import Foundation
@testable import IIJFetcher

func service<Entry>(_ id: String, _ entries: [Entry]) -> UsageService<Entry> {
    .init(lineID: id, titlePrimary: id, titleDetail: nil, entries: entries)
}

func month(_ label: String, _ high: Double?, _ low: Double? = nil, hasData: Bool = true) -> MonthlyUsageEntry {
    .init(monthLabel: label, highSpeedGB: high, lowSpeedGB: low, note: nil, hasData: hasData)
}

func day(_ label: String, _ high: Double?, _ low: Double? = nil, hasData: Bool = true) -> DailyUsageEntry {
    .init(dateLabel: label, highSpeedMB: high, lowSpeedMB: low, note: nil, hasData: hasData)
}

func traffic(_ ids: [String], total: Double? = 10, remaining: Double? = 5) -> TrafficSummary {
    .init(serviceInfoList: ids.map {
        .init(id: $0, serviceCode: nil, groupServiceCode: nil, totalCapacity: total,
              remainingDataGB: remaining, planName: "現在のプラン", phoneNo: "070-0000-0001")
    })
}

func fixturePayload(at date: Date, top: TrafficSummary = traffic(["line"]), daily: [DailyUsageService] = [],
                    monthly: [MonthlyUsageService] = [], historyFetchedAt: Date? = nil) -> AggregatePayload {
    .init(fetchedAt: date, top: top,
          bill: .init(billList: [.init(billingNumber: "bill", month: "202610", totalAmount: 1000, isUnpaid: false)]),
          serviceStatus: .init(serviceInfoList: []), monthlyUsage: monthly, dailyUsage: daily,
          historyFetchedAt: historyFetchedAt)
}

let fixtureCredentials = Credentials(mioId: "fixture-id", password: "fixture-password")

func gapiFixture(_ name: String) throws -> Data {
    let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    return try Data(contentsOf: folder.appendingPathComponent("../../../../Tests/Fixtures/GAPI/\(name).json"))
}

func decode<T: Decodable>(_ json: String, as type: T.Type = T.self) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}
