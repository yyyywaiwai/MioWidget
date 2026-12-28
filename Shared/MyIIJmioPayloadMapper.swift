import Foundation

enum MyIIJmioPayloadMapper {
    static func aggregatePayload(
        lineInfo: GAPILineInfoResponse, dataTraffic: GAPIDataTrafficResponse, contract: GAPIContractResponse,
        usageFee: GAPIUsageFeeResponse, pastTraffic: [GAPIPastTrafficResult],
        now: Date = Date(), calendar: Calendar = UsageDateLabel.calendar
    ) -> AggregatePayload {
        let billing = bill(usageFee: usageFee)
        return AggregatePayload(
            fetchedAt: now, top: top(dataTraffic: dataTraffic), bill: billing,
            serviceStatus: serviceStatus(contract: contract, dataTraffic: dataTraffic),
            monthlyUsage: monthlyUsage(from: pastTraffic, now: now, calendar: calendar),
            dailyUsage: mergeRecentUsage(pastTraffic, dataTraffic: dataTraffic, now: now, calendar: calendar),
            billDetails: billing.billList.reduce(into: [:]) { details, entry in
                details[entry.id] = billDetail(entry: entry, usageFee: usageFee)
            }
        )
    }

    static func top(dataTraffic: GAPIDataTrafficResponse) -> TrafficSummary {
        TrafficSummary(serviceInfoList: dataTraffic.dataTraffic.resolvedLines.map { resolved in
            let line = resolved.line
            let current = line.thisMonthDataList
            let highSpeed: Bool? = switch current?.couponStatus {
            case 0: false
            case 1: true
            default: nil
            }
            let remaining = gigabytes(current?.availableDataTraffic, current?.availableDataTrafficUnit)
                ?? (line.expireList.isEmpty ? line.couponValue : line.expireList.reduce(0) {
                    $0 + (gigabytes($1.remainingDataTraffic, $1.dataUnit) ?? 0)
                })
            return .init(id: resolved.id, serviceCode: resolved.serviceCode, groupServiceCode: line.groupServiceCode,
                         totalCapacity: gigabytes(current?.maxDataTraffic, current?.maxDataTrafficUnit),
                         remainingDataGB: remaining.map { max($0, 0) }, planName: resolved.planName, phoneNo: resolved.phone,
                         highSpeedEnabled: resolved.lineServiceCode?.isEmpty == false ? highSpeed : nil)
        })
    }

    static func bill(usageFee: GAPIUsageFeeResponse) -> BillSummaryResponse {
        BillSummaryResponse(billList: usageFee.billingSummary.map {
            .init(billingNumber: $0.billingNo, month: normalizedYearMonth($0.billingMonth),
                  totalAmount: $0.totalAmount, isUnpaid: nil)
        })
    }

    static func billDetail(entry: BillSummaryResponse.BillEntry, usageFee: GAPIUsageFeeResponse) -> BillDetailResponse? {
        let expectedMonth = normalizedYearMonth(entry.month)
        guard let summary = usageFee.billingSummary.first(where: { candidate in
            if let number = candidate.billingNo, let expected = entry.billingNumber { return number == expected }
            return normalizedYearMonth(candidate.billingMonth) == expectedMonth
        }) else { return nil }

        let amount = summary.totalAmount
        return .init(monthText: formattedMonth(summary.billingMonth),
                     totalAmountText: amount.map { currencyText(Double($0)) } ?? "-",
                     totalAmount: amount, taxBreakdowns: [], sections: summary.detailDataList.map { section in
            let items = section.detailItemList.map {
                BillDetailResponse.Item(title: $0.title ?? "明細", detail: $0.remarks, quantityText: $0.quantity,
                                        unitPriceText: $0.unitPrice.map(currencyText), amountText: $0.amount.map(currencyText))
            }
            return .init(title: section.label ?? "請求明細", items: items, subtotalText: section.subTotal.map(currencyText))
        })
    }

    static func serviceStatus(contract: GAPIContractResponse, dataTraffic: GAPIDataTrafficResponse) -> ServiceStatusResponse {
        let contracts = contract.contract.allLines
        let byService = Dictionary(grouping: contracts, by: \.serviceCode)
        let byLine = Dictionary(grouping: contracts, by: \.lineServiceCode)
        return .init(serviceInfoList: dataTraffic.dataTraffic.resolvedLines.map { line in
            let match = (line.lineServiceCode == nil ? byService[line.serviceCode] : byLine[line.lineServiceCode])?.first
            let simType = match?.eSim.map { $0 == 1 ? "eSIM" : "SIM" }
            return .init(id: line.id, simInfoList: [.init(simType: simType, status: match?.serviceStatus)],
                         serviceCodePrefix: line.serviceCode.map { String($0.prefix(3)) },
                         planCode: match?.chargePlan ?? line.parentPlanCode, status: match?.serviceStatus)
        })
    }

    static func monthlyUsage(from results: [GAPIPastTrafficResult], now: Date, calendar: Calendar) -> [MonthlyUsageService] {
        let monthLabel = monthFormatter(now, calendar: calendar)
        return results.map { result in
            result.line.usage(result.response.lastFiveMonthInfo.map {
                .init(monthLabel: monthLabel($0.month),
                      highSpeedGB: gigabytes(Double($0.dataTraffic ?? ""), result.response.lastFiveMonthDataUnit),
                      lowSpeedGB: nil, note: nil, hasData: $0.dataTraffic != nil)
            })
        }
    }

    static func mergeRecentUsage(_ history: [GAPIPastTrafficResult], dataTraffic: GAPIDataTrafficResponse,
                                 now: Date = Date(), calendar: Calendar = UsageDateLabel.calendar) -> [DailyUsageService] {
        let monthLabel = monthFormatter(now, calendar: calendar)
        let past = Dictionary(history.lazy.map { ($0.line.id, $0.response) }, uniquingKeysWith: { first, _ in first })
        return dataTraffic.dataTraffic.resolvedLines.map { line in
            let response = past[line.id]
            let currentMonth = monthLabel(response?.thisMonthInfo?.month)
            var entries = (response?.thisMonthDailyInfo ?? []).compactMap { day -> DailyUsageEntry? in
                guard let date = Int(day.date ?? ""), (1...31).contains(date) else { return nil }
                return DailyUsageEntry(dateLabel: currentMonth + String(format: "%02d日", date),
                                       highSpeedMB: megabytes(day.dataTraffic, day.dataTrafficUnit), lowSpeedMB: nil,
                                       note: day.dayOfWeek, hasData: day.dataTraffic != nil)
            }
            let recent = line.line.lastSevenDaysDataList
            for day in recent?.dailyDataList ?? [] where day.high != nil || day.low != nil {
                guard let month = Int(day.month ?? ""), (1...12).contains(month),
                      let date = Int(day.date ?? ""), (1...31).contains(date) else { continue }
                let label = monthLabel(day.month) + String(format: "%02d日", date)
                entries.removeAll { $0.id == label }
                entries.append(.init(dateLabel: label, highSpeedMB: megabytes(day.high, recent?.lastSevenDaysDataHighUnit),
                                     lowSpeedMB: megabytes(day.low, recent?.lastSevenDaysDataLowUnit),
                                     note: day.dayOfWeek, hasData: true))
            }
            return line.usage(entries.sorted { $0.id > $1.id })
        }
    }

    private static func gigabytes(_ value: Double?, _ unit: String?) -> Double? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        let unit = unit?.uppercased() ?? "GB"
        if unit.contains("TB") { return value * 1024 }
        if unit.contains("MB") { return value / 1024 }
        if unit.contains("KB") { return value / (1024 * 1024) }
        return value
    }

    private static func megabytes(_ value: String?, _ unit: String?) -> Double? {
        gigabytes(Double(value ?? ""), unit ?? "MB").map { $0 * 1024 }
    }

    private static func normalizedYearMonth(_ raw: String?) -> String? {
        guard let digits = raw?.filter(\.isNumber), digits.count >= 5,
              let month = Int(digits.dropFirst(4).prefix(2)) else { return raw }
        return digits.prefix(4) + String(format: "%02d", month)
    }

    private static func formattedMonth(_ raw: String?) -> String {
        guard let value = normalizedYearMonth(raw), value.count >= 6 else { return raw ?? "-" }
        return "\(value.prefix(4))年\(Int(value.suffix(2)) ?? 0)月"
    }

    private static func monthFormatter(_ now: Date, calendar: Calendar) -> (String?) -> String {
        let current = calendar.component(.month, from: now)
        let year = calendar.component(.year, from: now)
        return { raw in
            let month = Int(raw ?? "") ?? current
            return String(format: "%04d年%02d月", month > current ? year - 1 : year, month)
        }
    }

    nonisolated private static func currencyText(_ value: Double) -> String {
        if let integer = Int(exactly: value) { return "\(integer)円" }
        return String(format: "%.2f", value).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression) + "円"
    }
}

private extension GAPIResolvedTrafficLine {
    func usage<Entry>(_ entries: [Entry]) -> UsageService<Entry> {
        .init(lineID: id, titlePrimary: planName ?? "IIJmio回線", titleDetail: phone, entries: entries)
    }
}
