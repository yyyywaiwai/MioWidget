import Foundation

enum WidgetKind { static let remainingData = "RemainingDataWidget" }

struct WidgetServiceSnapshot: Codable, Equatable {
    let serviceName, phoneNumber: String
    let totalCapacityGB, remainingGB: Double

    var usedGB: Double { max(totalCapacityGB - remainingGB, 0) }
    var remainingRatio: Double { ratio(of: remainingGB) }
    var usedRatio: Double { ratio(of: usedGB) }

    private func ratio(of value: Double) -> Double {
        totalCapacityGB > 0 ? min(max(value / totalCapacityGB, 0), 1) : 0
    }
}

struct WidgetSnapshot: Codable, Equatable {
    let fetchedAt: Date
    let primaryService: WidgetServiceSnapshot?
    private(set) var isRefreshing = false
    private(set) var successUntil: Date?

    static let placeholder = WidgetSnapshot(
        fetchedAt: Date(),
        primaryService: .init(serviceName: "ギガプラン", phoneNumber: "070-0000-0000",
                              totalCapacityGB: 20, remainingGB: 12.4)
    )

    func showsSuccess(at date: Date) -> Bool { successUntil.map { $0 > date } ?? false }

    func updatingRefreshingState(_ isRefreshing: Bool) -> Self {
        var copy = self
        copy.isRefreshing = isRefreshing
        return copy
    }

    func updatingSuccessUntil(_ date: Date?) -> Self {
        var copy = self
        copy.successUntil = date
        return copy
    }
}

extension WidgetSnapshot {
    // 更新状態がない旧キャッシュも読み込めるよう、デコードだけをカスタマイズする。
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        fetchedAt = try values.decode(Date.self, forKey: .fetchedAt)
        primaryService = try values.decodeIfPresent(WidgetServiceSnapshot.self, forKey: .primaryService)
        isRefreshing = try values.decodeIfPresent(Bool.self, forKey: .isRefreshing) ?? false
        successUntil = try values.decodeIfPresent(Date.self, forKey: .successUntil)
    }
}
