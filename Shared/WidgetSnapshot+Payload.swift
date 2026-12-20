import Foundation

extension WidgetSnapshot {
    /// dailyUsageWithHistory には前回値が含まれるため、実際に取得したデータを別に渡す。
    enum UsageUpdate {
        case full
        case traffic([DailyUsageService])
        case thirtyDays(Date)
        case highSpeed(String, Date)
    }

    init?(payload: AggregatePayload, fallback: WidgetSnapshot? = nil, update: UsageUpdate = .full) {
        guard !payload.top.serviceInfoList.isEmpty else { return nil }
        let receivedAt: Date
        let fresh: [DailyUsageService]
        switch update {
        case .full:
            receivedAt = payload.fetchedAt
            fresh = payload.dailyUsage
        case .traffic(let services):
            receivedAt = payload.fetchedAt
            fresh = services
        case .thirtyDays(let date):
            receivedAt = date
            fresh = payload.thirtyDayUsage ?? []
        case .highSpeed(_, let date):
            receivedAt = date
            fresh = []
        }
        let labels = WidgetSample.labels(endingAt: receivedAt, daily: true)
        let days = Set(labels)
        let months = Set(WidgetSample.labels(endingAt: payload.fetchedAt, daily: false))
        let daily = payload.dailyUsageWithHistory
        let services = payload.top.serviceInfoList.enumerated().map { index, service in
            let previous = fallback?.services.first { $0.id == service.id }
            var retryAfter = previous?.highSpeedRetryAfter.flatMap { $0 > receivedAt ? $0 : nil }
            if case .highSpeed(let id, _) = update, id == service.id { retryAfter = nil }
            // 同じ回線の実測値だけで補い、容量が不明なときは残量から割合を推定しない。
            let measured = service.remainingDataGB.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
            let remaining = measured ?? previous?.remainingGB
            let remainingDate = measured != nil ? payload.fetchedAt : previous?.remainingFetchedAt ?? fallback?.fetchedAt
            let total = [service.totalCapacity, previous?.totalCapacityGB].compactMap { $0 }
                .first { $0.isFinite && $0 > 0 }
            let usage = Self.totals(for: service.id, in: daily, labels: days)
            let supplied = Self.suppliedDays(for: service.id, displayed: Set(usage.keys),
                                             fresh: fresh, update: update, payload: payload)
            let todayDate = labels.last.flatMap { label -> Date? in
                guard usage[label] != nil else { return nil }
                if supplied.contains(label) { return receivedAt }
                guard previous?.dailyMB[label] != nil else { return nil }
                return previous?.todayFetchedAt
            }
            return WidgetServiceSnapshot(
                id: service.id, number: index + 1, serviceName: service.displayPlanName, phoneSuffix: service.phoneSuffix,
                totalCapacityGB: total, remainingGB: remaining,
                highSpeedEnabled: service.highSpeedEnabled,
                highSpeedRetryAfter: retryAfter,
                remainingFetchedAt: remaining == nil ? nil : remainingDate,
                todayFetchedAt: todayDate,
                dailyFetchedAt: usage.isEmpty ? nil : (supplied.isEmpty ? previous?.dailyFetchedAt : receivedAt),
                dailyMB: usage,
                monthlyGB: Self.totals(for: service.id, in: payload.monthlyUsage, labels: months)
            )
        }
        let bills = Dictionary(grouping: payload.bill.billList, by: \.month).compactMap { month, entries -> WidgetSample? in
            guard let month, month.count == 6, month.allSatisfy(\.isNumber),
                  let number = Int(month.suffix(2)), (1...12).contains(number) else { return nil }
            let amounts = entries.compactMap(\.totalAmount)
            let total = amounts.count == entries.count ? amounts.map(Double.init).reduce(0, +) : nil
            return WidgetSample(id: "\(month.prefix(4))年\(month.suffix(2))月", value: total)
        }.sorted { $0.id < $1.id }
        let activeStart = fallback?.refreshStartedAt.flatMap {
            receivedAt.timeIntervalSince($0) < Self.refreshTimeout ? $0 : nil
        }
        self.init(fetchedAt: payload.fetchedAt, services: services, bills: Array(bills.suffix(6)),
                  historyFetchedAt: payload.historyFetchedAt,
                  refreshStartedAt: activeStart, successUntil: fallback?.successUntil)
        // 回線情報の再取得または対象回線の変更成功だけで、切替失敗の表示を解除する。
        switch update {
        case .thirtyDays:
            failedHighSpeedLineIDs = fallback?.failedHighSpeedLineIDs
            highSpeedChangedAt = fallback?.highSpeedChangedAt
        case .highSpeed(let id, let date):
            failedHighSpeedLineIDs = fallback?.failedHighSpeedLineIDs?.subtracting([id])
            highSpeedChangedAt = date
        case .full, .traffic:
            break
        }
    }

    private static func suppliedDays(for id: String, displayed: Set<String>, fresh: [DailyUsageService],
                                     update: UsageUpdate, payload: AggregatePayload) -> Set<String> {
        let received = Set(totals(for: id, in: fresh, labels: displayed).keys)
        guard case .thirtyDays = update else { return received }
        // GAPI の高速・低速がそろっている日は30日表を取得しても値の出所は変わらない。
        let primary = payload.dailyUsage.first { $0.lineID == id }?.entries ?? []
        let history = fresh.first { $0.lineID == id }?.entries ?? []
        return received.filter { label in
            let row = primary.first { $0.id == label && $0.hasData }
            let extra = history.first { $0.id == label }
            return (row?.highSpeedMB == nil && extra?.highSpeedMB != nil)
                || (row?.lowSpeedMB == nil && extra?.lowSpeedMB != nil)
        }
    }

    private static func totals<Entry>(for id: String, in services: [UsageService<Entry>],
                                      labels: Set<String>) -> [String: Double] {
        guard let service = services.first(where: { $0.lineID == id }) else { return [:] }
        var totals: [String: Double] = [:]
        for row in service.entries where labels.contains(row.id) && row.hasData {
            guard row.highSpeed != nil || row.lowSpeed != nil, (row.highSpeed ?? 0) >= 0,
                  (row.lowSpeed ?? 0) >= 0, row.total.isFinite else { continue }
            totals[row.id] = row.total
        }
        return totals
    }
}
