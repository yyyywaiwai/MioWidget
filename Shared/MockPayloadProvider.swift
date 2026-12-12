import Foundation

extension Credentials {
    var isMock: Bool {
        let demo = MockPayloadProvider.credentials
        return mioId.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(demo.mioId) == .orderedSame
            && password.trimmingCharacters(in: .whitespacesAndNewlines) == demo.password
    }
}

enum MockPayloadProvider {
    static let credentials = Credentials(mioId: "iiyokoiyo@example.com", password: "810")

    static func aggregatePayload() -> AggregatePayload {
        let id = "hdu92847356", phone = "070-5283-7491"
        let line = TrafficSummary.ServiceInfo(id: id, serviceCode: "hdc92847349", groupServiceCode: nil,
                                             totalCapacity: 10, remainingDataGB: 1.8, planName: "ギガプラン", phoneNo: phone)
        let status = ServiceStatusResponse.ServiceStatus(id: id, simInfoList: [.init(simType: "SIM", status: "利用中")],
                                                        serviceCodePrefix: "hdc", planCode: "CN1000", status: "利用中")
        let bills = [("111015580113", 1404), ("111005999429", 1404), ("110996481070", 904),
                     ("110987036127", 904), ("110977637436", 904), ("110968293003", 903),
                     ("110959041819", 903), ("110949886453", 1349), ("110939799284", 4353)]
        let bill = BillSummaryResponse(billList: bills.enumerated().map { index, row in
            .init(billingNumber: row.0, month: String(202511 - index), totalAmount: row.1, isUnpaid: false)
        })

        // 高速・低速のペアを新しい順に並べる。欠測と 0 は区別する。
        let months: [(Double, Double)?] = [
            (7.71, 0.01), (10.58, 0.07), (27.86, 0), (20.2, 0), (12.03, 0), (16.04, 0),
            (11.51, 0), (19.45, 0), (8.81, 0.01), (6.04, 0.18), nil, nil
        ]
        let monthly = months.enumerated().map { index, pair in
            MonthlyUsageEntry(monthLabel: "2025年\(12 - index)月", highSpeedGB: pair?.0, lowSpeedGB: pair?.1,
                              note: pair == nil ? "データ利用はありません" : nil, hasData: pair != nil)
        }
        let days: [(Double, Double?)] = [
            (674, nil), (0, 0), (143, 0), (399, 0), (277, 0), (645, 0), (164, 0), (462, 0),
            (305, 0), (486, 0), (1132, 0), (237, 0), (319, 0), (125, 0), (410, 0), (389, 0),
            (1130, 0), (610, 0), (292, 1), (0, 36), (0, 22), (0, 0), (0, 0), (282, 6),
            (371, 0), (77, 0), (78, 0), (228, 0), (195, 0), (455, 0), (663, 0)
        ]
        let daily = days.enumerated().map { index, pair in
            let date = index < 19 ? "2025年12月\(19 - index)日" : "2025年11月\(49 - index)日"
            return DailyUsageEntry(dateLabel: date, highSpeedMB: pair.0, lowSpeedMB: pair.1, note: nil, hasData: true)
        }
        return AggregatePayload(
            fetchedAt: Date(), top: .init(serviceInfoList: [line]), bill: bill, serviceStatus: .init(serviceInfoList: [status]),
            monthlyUsage: [.init(lineID: id, titlePrimary: phone,
                                 titleDetail: "（音声・タイプA） / hdc92847349 （ / 10ギガプラン） / 8981300012345678901", entries: monthly)],
            dailyUsage: [.init(lineID: id, titlePrimary: phone,
                               titleDetail: "（音声・タイプA） / hdc92847349（10ギガプラン）8981300012345678901", entries: daily)]
        )
    }

    static func billDetail(for entry: BillSummaryResponse.BillEntry) -> BillDetailResponse? {
        guard entry.month != nil, let total = entry.totalAmount else { return nil }
        let callFee = switch total {
        case ..<1000: 0
        case ..<2000: Int.random(in: 50...200)
        default: Int.random(in: 100...500)
        }
        let universalFee = 3
        func section(_ title: String, _ item: String, detail: String? = nil, amount: Int,
                     quantity: String = "1", price: String? = nil) -> BillDetailResponse.Section {
            let yen = "¥\(amount)"
            return .init(title: title, items: [.init(title: item, detail: detail, quantityText: quantity,
                                                      unitPriceText: price ?? yen, amountText: yen)], subtotalText: yen)
        }
        var sections = [section("基本料金", "ギガプラン（音声通話機能付き）", detail: "10GBプラン",
                                amount: total - callFee - universalFee)]
        if callFee > 0 {
            sections.append(section("通話・通信料", "国内音声通話料", detail: "携帯電話宛", amount: callFee,
                                    quantity: "\(callFee / 11)秒", price: "¥11/30秒"))
        }
        sections.append(section("その他の料金", "ユニバーサルサービス料", amount: universalFee))
        let subtotal = Int(Double(total) / 1.1)
        return BillDetailResponse(monthText: entry.formattedMonth + "分", totalAmountText: "¥\(total.formatted())",
                                  totalAmount: total, taxBreakdowns: [
                                      .init(label: "10%対象", amountText: "¥\(subtotal)", taxLabel: "消費税等（10%）",
                                            taxAmountText: "¥\(total - subtotal)")
                                  ], sections: sections)
    }
}
