import Foundation

private extension KeyedDecodingContainer {
    // GAPI の配列は欠落・null だけを空扱いにし、型違いや要素不正はエラーにする。
    func decode<Element: Decodable>(_ type: [Element].Type, forKey key: Key) throws -> [Element] {
        try decodeIfPresent(type, forKey: key) ?? []
    }

    func decode<Value>(_ type: GAPIScalar<Value>.Type, forKey key: Key) throws -> GAPIScalar<Value> {
        try decodeIfPresent(type, forKey: key) ?? .init()
    }
}

// 数値と文字列が混在するフィールドだけ、型違いでも他の値を残す。
@propertyWrapper struct GAPIScalar<Value: Decodable & LosslessStringConvertible>: Decodable {
    let wrappedValue: Value?
    init() { wrappedValue = nil }

    init(from decoder: Decoder) throws {
        let field = try decoder.singleValueContainer()
        if let value = try? field.decode(Value.self) {
            wrappedValue = value
        } else if Value.self == String.self, let integer = try? field.decode(Int.self) {
            wrappedValue = Value(String(integer))
        } else if Value.self == String.self, let number = try? field.decode(Double.self) {
            wrappedValue = Value(Int(exactly: number).map(String.init) ?? String(number))
        } else if let text = try? field.decode(String.self) {
            wrappedValue = Value(Value.self == Double.self ? text.replacingOccurrences(of: ",", with: "") : text)
        } else {
            wrappedValue = nil
        }
    }
}

struct GAPILoginResponse: Decodable {
    let mioId, token: String
    let contractorName: String?
}

struct GAPIFrontTokenResponse: Decodable {
    let mioId: String?
    let token: String
}

struct GAPICouponResponse: Decodable {
    // エラー応答では回線情報がない場合もある。成功時は全項目を送信値と照合する。
    let mioId, serviceCode, lineServiceCode: String?
    @GAPIScalar var couponStatus: Int?
    @GAPIScalar var statusCode: Int?
}

struct GAPILineInfoResponse: Decodable {
    let mioId: String?
    let lineInfo: GAPILines<GAPILineInfoLine>
}

struct GAPIContractResponse: Decodable {
    let mioId: String?
    let contract: GAPILines<GAPIContractLine>
}

struct GAPILines<Line: Decodable>: Decodable {
    let hdcList, hddList: [Line]
    var allLines: [Line] { hdcList + hddList }
}

struct GAPILineInfoLine: Decodable {
    let serviceCode, lineServiceCode, groupServiceCode: String?
    let planName, telNo, number: String?
}

struct GAPIContractLine: Decodable {
    let serviceCode, lineServiceCode, groupServiceCode: String?
    let planName, telNo: String?
    @GAPIScalar var serviceStatus: String?
    @GAPIScalar var chargePlan: String?
    @GAPIScalar var eSim: Int?
}

struct GAPIDataTrafficResponse: Decodable {
    let mioId: String?
    let dataTraffic: GAPIDataTraffic
}

struct GAPIDataTraffic: Decodable {
    let resolvedLines: [GAPIResolvedTrafficLine]

    // 通信と各マッピングで同じ回線を使えるよう、復号時に優先順で一度だけ確定する。
    init(from decoder: Decoder) throws {
        struct Lists: Decodable {
            let hdcList: [GAPITrafficLine]
            let hddList, mainHdd: [GAPITrafficGroup]
        }
        let lists = try Lists(from: decoder)
        var lines = lists.hdcList.map { GAPIResolvedTrafficLine(line: $0, parentServiceCode: nil, parentPlanCode: nil) }
        for group in lists.hddList + lists.mainHdd {
            for line in group.lineServiceCodeList {
                lines.append(.init(line: line, parentServiceCode: group.serviceCode, parentPlanCode: group.planCode))
            }
        }
        var seen = Set<String>()
        resolvedLines = lines.filter { !$0.id.isEmpty && seen.insert($0.id).inserted }
    }
}

struct GAPITrafficGroup: Decodable {
    let serviceCode, planCode: String?
    let lineServiceCodeList: [GAPITrafficLine]
}

struct GAPITrafficLine: Decodable {
    let serviceCode, lineServiceCode, groupServiceCode: String?
    let planName, telNo, msIsdn: String?
    @GAPIScalar var couponValue: Double?
    let expireList: [GAPIExpireEntry]
    let thisMonthDataList: GAPIThisMonthData?
    let lastSevenDaysDataList: GAPILastSevenDaysData?
}

struct GAPIResolvedTrafficLine {
    let line: GAPITrafficLine
    let parentServiceCode, parentPlanCode: String?

    var id: String { lineServiceCode ?? serviceCode ?? "" }
    var serviceCode: String? { line.serviceCode ?? parentServiceCode }
    var lineServiceCode: String? { line.lineServiceCode }
    var phone: String? { line.telNo ?? line.msIsdn }
    var planName: String? { line.planName ?? parentPlanCode }
}

struct GAPIExpireEntry: Decodable {
    @GAPIScalar var expireYear: String?
    @GAPIScalar var expireMonth: String?
    @GAPIScalar var remainingDataTraffic: Double?
    let dataUnit: String?
}

struct GAPIThisMonthData: Decodable {
    @GAPIScalar var availableDataTraffic: Double?
    let availableDataTrafficUnit: String?
    @GAPIScalar var maxDataTraffic: Double?
    let maxDataTrafficUnit: String?
    @GAPIScalar var couponStatus: Int?
    @GAPIScalar var regulationStatus: Int?
    @GAPIScalar var dataShare: Int?
    @GAPIScalar var usePeriod: String?
}

struct GAPILastSevenDaysData: Decodable {
    let lastSevenDays, lastSevenDaysDataHighUnit, lastSevenDaysDataLowUnit: String?
    let dailyDataList: [GAPILastSevenDaysEntry]
}

struct GAPILastSevenDaysEntry: Decodable { let month, date, dayOfWeek, high, low: String? }

struct GAPIUsageFeeResponse: Decodable {
    @GAPIScalar var billingTotalAmount: String?
    let billingSummary: [GAPIBillingSummary]
}

struct GAPIBillingSummary: Decodable {
    @GAPIScalar var billingMonth: String?
    @GAPIScalar var billingNo: String?
    @GAPIScalar var billingTotalAmount: String?
    let detailDataList: [GAPIBillingDetailSection]
    let remarksList: [String]
    var totalAmount: Int? { billingTotalAmount.flatMap { Int($0.filter(\.isNumber)) } }
}

struct GAPIBillingDetailSection: Decodable {
    let label: String?
    @GAPIScalar var subTotal: Double?
    let detailItemList: [GAPIBillingDetailItem]
}

struct GAPIBillingDetailItem: Decodable {
    let title, remarks: String?
    @GAPIScalar var amount: Double?
    @GAPIScalar var quantity: String?
    @GAPIScalar var unitPrice: Double?
}

struct GAPIPastDataTrafficResponse: Decodable {
    let serviceCode, lastFiveMonthDataUnit: String?
    let lastFiveMonthInfo: [GAPIPastMonthEntry]
    let thisMonthInfo: GAPIPastMonthEntry?
    let thisMonthDailyInfo: [GAPIPastDayEntry]
}

struct GAPIPastMonthEntry: Decodable {
    @GAPIScalar var month: String?
    @GAPIScalar var dataTraffic: String?
}

struct GAPIPastDayEntry: Decodable {
    @GAPIScalar var date: String?
    @GAPIScalar var dayOfWeek: String?
    @GAPIScalar var dataTraffic: String?
    let dataTrafficUnit: String?
}

struct GAPIPastTrafficResult {
    let line: GAPIResolvedTrafficLine
    let response: GAPIPastDataTrafficResponse
}
