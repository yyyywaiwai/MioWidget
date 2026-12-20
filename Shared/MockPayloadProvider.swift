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

    static var webBilling: BillSummaryResponse {
        let amounts = [1404, 1404, 904, 904, 904, 903, 903, 1349, 4353, 1170, 1225, 1130]
        return .init(billList: amounts.enumerated().map { index, amount in
            let month = index == 11 ? "202412" : String(202511 - index)
            return .init(billingNumber: nil, month: month, totalAmount: amount, isUnpaid: false, billNoList: ["web-\(index)"])
        })
    }

    static func aggregatePayload(now: Date = Date(), previous: AggregatePayload? = nil,
                                 includeHistory: Bool = false) -> AggregatePayload {
        // 同名のプランを含め、回線の切替と残量の警告色を確認できるようにする。
        let lines: [(id: String, phone: String, capacity: Int, remaining: Double, dayOffset: Int)] = [
            ("hdu92847356", "070-5283-7491", 10, 1.8, 0),
            ("hdu92847357", "070-0000-0284", 25, 14.42, 1),
            ("hdu92847358", "080-0000-3165", 35, 7.14, 10),
            ("hdu92847359", "090-0000-8032", 55, 34.8, 18)
        ]
        let bill = BillSummaryResponse(billList: webBilling.billList.prefix(3).map {
            .init(billingNumber: $0.month, month: $0.month, totalAmount: $0.totalAmount, isUnpaid: nil)
        })

        // 高速・低速のペアを新しい順に並べる。欠測と 0 は区別する。
        let months: [(Double, Double)?] = [
            (7.71, 0.01), (10.58, 0.07), (27.86, 0), (20.2, 0), (12.03, 0), (16.04, 0),
            (11.51, 0), (19.45, 0), (8.81, 0.01), (6.04, 0.18), nil, nil
        ]
        let days: [(Double, Double?)] = [
            (674, nil), (0, 0), (143, 0), (399, 0), (277, 0), (645, 0), (164, 0), (462, 0),
            (305, 0), (486, 0), (1132, 0), (237, 0), (319, 0), (125, 0), (410, 0), (389, 0),
            (1130, 0), (610, 0), (292, 1), (0, 36), (0, 22), (0, 0), (0, 0), (282, 6),
            (371, 0), (77, 0), (78, 0), (228, 0), (195, 0), (455, 0), (663, 0)
        ]
        let calendar = UsageDateLabel.calendar
        func label(_ component: Calendar.Component, _ index: Int) -> String {
            let date = calendar.date(byAdding: component, value: -index, to: now) ?? now
            let month = "\(calendar.component(.year, from: date))年\(calendar.component(.month, from: date))月"
            return component == .month ? month : month + "\(calendar.component(.day, from: date))日"
        }

        var services: [TrafficSummary.ServiceInfo] = []
        var statuses: [ServiceStatusResponse.ServiceStatus] = []
        var monthly: [MonthlyUsageService] = []
        var daily: [DailyUsageService] = []
        for (offset, line) in lines.enumerated() {
            let code = "hdc\(92847349 + offset)"
            let detail = "（音声・タイプA） / \(code)（\(line.capacity)ギガプラン）"
            services.append(.init(id: line.id, serviceCode: code, groupServiceCode: nil, totalCapacity: Double(line.capacity),
                                  remainingDataGB: line.remaining, planName: "ギガプラン", phoneNo: line.phone,
                                  highSpeedEnabled: previous?.top.switchableLine(id: line.id)?.highSpeedEnabled ?? (offset != 1)))
            statuses.append(.init(id: line.id, simInfoList: [.init(simType: "SIM", status: "利用中")],
                                  serviceCodePrefix: "hdc", planCode: "CN\(line.capacity * 100)", status: "利用中"))
            let monthEntries = months.indices.map { index in
                let pair = months[(index + offset) % months.count]
                return MonthlyUsageEntry(monthLabel: label(.month, index), highSpeedGB: pair?.0, lowSpeedGB: pair?.1,
                                         note: pair == nil ? "データ利用はありません" : nil, hasData: pair != nil)
            }
            let dayEntries = days.indices.prefix(includeHistory ? 30 : 7).map { index in
                let pair = days[(index + line.dayOffset) % days.count]
                return DailyUsageEntry(dateLabel: label(.day, index), highSpeedMB: pair.0, lowSpeedMB: pair.1,
                                       note: nil, hasData: true)
            }
            monthly.append(.init(lineID: line.id, titlePrimary: line.phone, titleDetail: detail, entries: monthEntries))
            daily.append(.init(lineID: line.id, titlePrimary: line.phone, titleDetail: detail, entries: dayEntries))
        }
        return AggregatePayload(fetchedAt: now, top: .init(serviceInfoList: services), bill: bill,
                                serviceStatus: .init(serviceInfoList: statuses), monthlyUsage: monthly, dailyUsage: daily,
                                thirtyDayUsage: previous?.thirtyDayUsage)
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
