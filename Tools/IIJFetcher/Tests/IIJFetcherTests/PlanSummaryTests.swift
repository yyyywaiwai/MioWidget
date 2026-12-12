import XCTest
@testable import IIJFetcher

final class PlanSummaryTests: XCTestCase {
    private func summary(_ name: String, capacity: Double? = 25) -> String {
        TrafficSummary.ServiceInfo(id: "line", serviceCode: nil, groupServiceCode: nil,
                                   totalCapacity: capacity, remainingDataGB: nil, planName: name, phoneNo: nil).planSummary
    }

    func testPlanSummary_keepsOriginalNameWhenCapacityIsAlreadyShown() {
        for name in ["ギガプラン 音声SIM 25GB", "25 gbプラン", "（２５　ＧＢ）", "25.0 GB"] {
            XCTAssertEqual(summary(name), name)
        }
    }

    func testPlanSummary_appendsOnlyKnownCapacityThatIsNotInName() {
        for name in ["ギガプラン", "125GB", "1.25GB", "25Gbps"] {
            XCTAssertEqual(summary(name), "\(name) · 25 GB")
        }
        XCTAssertEqual(summary("ギガプラン", capacity: nil), "ギガプラン")
    }
}
