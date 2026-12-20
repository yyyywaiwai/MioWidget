import Foundation

struct Credentials: Codable, Equatable {
    var mioId, password: String
    var isComplete: Bool { !mioId.isEmpty && !password.isEmpty }
}

struct MyIIJmioSession: Codable, Equatable {
    let token, mioId: String
    let contractorName: String?
    let appVersion: String
    let createdAt: Date
}

/// GAPIの回線IDと数値を正本にする。会員サイトのクーポン連番は使用しない。
struct TrafficSummary: Codable {
    var serviceInfoList: [ServiceInfo]

    func switchableLine(id: String) -> ServiceInfo? {
        let matches = serviceInfoList.filter { $0.id == id }
        guard !id.isEmpty, matches.count == 1, let line = matches.first,
              line.serviceCode?.isEmpty == false, line.highSpeedEnabled != nil else { return nil }
        return line
    }

    struct ServiceInfo: Codable, Identifiable {
        let id: String
        let serviceCode, groupServiceCode: String?
        let totalCapacity, remainingDataGB: Double?
        let planName, phoneNo: String?
        var highSpeedEnabled: Bool?
        var displayPlanName: String { planName ?? "未設定プラン" }
        var planSummary: String {
            guard let totalCapacity else { return displayPlanName }
            let name = displayPlanName.folding(options: .widthInsensitive, locale: nil).uppercased()
            let capacities = name.matches(of: #/([0-9]+(?:\.[0-9]+)?)\s*GB(?![A-Z])/#)
            if capacities.contains(where: { Double($0.1) == totalCapacity }) { return displayPlanName }
            return "\(displayPlanName) · \(totalCapacity.formatted()) GB"
        }

        var phoneLabel: String { phoneNo ?? "-" }
        var phoneSuffix: String? {
            guard let digits = phoneNo?.filter(\.isNumber), digits.count >= 4 else { return nil }
            return String(digits.suffix(4))
        }
    }
}

struct BillSummaryResponse: Codable {
    let billList: [BillEntry]

    struct BillEntry: Codable, Identifiable, Hashable {
        let billingNumber, month: String?
        let totalAmount: Int?
        let isUnpaid: Bool?
        var billNoList: [String]?
        var id: String { billingNumber ?? month ?? "unknown" }
        var formattedMonth: String { month.map { "\($0.prefix(4))年\($0.suffix(2))月" } ?? "-" }

        var formattedAmount: String {
            guard let totalAmount else { return "-" }
            let formatter = NumberFormatter()
            formatter.numberStyle = .currency
            formatter.currencySymbol = "¥"
            formatter.maximumFractionDigits = 0
            return formatter.string(from: NSNumber(value: totalAmount)) ?? "¥\(totalAmount)"
        }
    }
}

struct BillDetailResponse: Codable {
    let monthText, totalAmountText: String
    let totalAmount: Int?
    let taxBreakdowns: [TaxBreakdown]
    let sections: [Section]

    struct TaxBreakdown: Codable, Identifiable {
        let label, amountText: String
        let taxLabel, taxAmountText: String?
        var id: String { label + (taxLabel ?? "") }
    }

    struct Section: Codable, Identifiable {
        let title: String
        let items: [Item]
        let subtotalText: String?
        var id: String { title + (subtotalText ?? "") }
    }

    struct Item: Codable, Identifiable {
        let title: String
        let detail, quantityText, unitPriceText, amountText: String?
        var id: String { [title, detail, amountText].compactMap { $0 }.joined(separator: "|") }
    }
}

struct ServiceStatusResponse: Codable {
    let serviceInfoList: [ServiceStatus]

    struct ServiceStatus: Codable, Identifiable {
        let id: String
        let simInfoList: [SimInfo]?
        let serviceCodePrefix, planCode, status: String?

        struct SimInfo: Codable, Identifiable {
            let simType, status: String?
            var id: String { (simType ?? "?") + (status ?? "") }
        }
    }
}

struct AggregatePayload: Codable {
    let fetchedAt, historyFetchedAt: Date
    var top: TrafficSummary
    let bill: BillSummaryResponse
    let serviceStatus: ServiceStatusResponse
    let monthlyUsage: [MonthlyUsageService]
    let dailyUsage: [DailyUsageService]
    var thirtyDayUsage: [DailyUsageService]?
    let billDetails: [String: BillDetailResponse]

    var dailyUsageWithHistory: [DailyUsageService] {
        DailyUsageMerger.merge(history: thirtyDayUsage ?? [], current: dailyUsage)
    }

    init(fetchedAt: Date, top: TrafficSummary, bill: BillSummaryResponse, serviceStatus: ServiceStatusResponse,
         monthlyUsage: [MonthlyUsageService], dailyUsage: [DailyUsageService], billDetails: [String: BillDetailResponse] = [:],
         historyFetchedAt: Date? = nil, thirtyDayUsage: [DailyUsageService]? = nil) {
        self.fetchedAt = fetchedAt
        self.historyFetchedAt = historyFetchedAt ?? fetchedAt
        self.top = top
        self.bill = bill
        self.serviceStatus = serviceStatus
        self.monthlyUsage = monthlyUsage
        self.dailyUsage = dailyUsage
        self.billDetails = billDetails
        self.thirtyDayUsage = thirtyDayUsage
    }
}

enum WidgetRefreshError: LocalizedError {
    case missingCredentials, unmatchedThirtyDayLine

    var errorDescription: String? {
        switch self {
        case .missingCredentials: return "キーチェーンまたは入力済みの資格情報が見つかりませんでした"
        case .unmatchedThirtyDayLine: return "30日表とGAPIの回線を一意に照合できませんでした"
        }
    }
}
