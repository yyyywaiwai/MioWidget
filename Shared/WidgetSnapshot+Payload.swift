extension WidgetSnapshot {
    init?(payload: AggregatePayload, fallback: WidgetSnapshot? = nil) {
        guard let service = payload.top.serviceInfoList.first else { return nil }
        let previous = fallback?.primaryService
        let remaining = service.remainingDataGB ?? previous?.remainingGB ?? 0
        // 容量が未取得または 0GB でもゲージには正の上限を渡す。
        let total = [service.totalCapacity, previous?.totalCapacityGB].compactMap { $0 }
            .first { $0 > 0 } ?? max(remaining, 0.01)
        let primary = WidgetServiceSnapshot(serviceName: service.displayPlanName, phoneNumber: service.phoneLabel,
                                            totalCapacityGB: total, remainingGB: remaining)
        self.init(fetchedAt: payload.fetchedAt, primaryService: primary,
                  isRefreshing: fallback?.isRefreshing ?? false, successUntil: fallback?.successUntil)
    }
}
