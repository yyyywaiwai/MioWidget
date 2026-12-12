import WidgetKit

extension WidgetRefreshService {
    @MainActor @discardableResult
    func refreshAndLog(_ trigger: RefreshLogEntry.Trigger) async throws -> AggregatePayload {
        try await refreshAndLog(trigger) { $0.payload }
    }

    /// ショートカットの JSON 変換も成功してからログに成功を記録する。
    @MainActor
    func refreshAndLog<Output>(_ trigger: RefreshLogEntry.Trigger,
                               transform: (RefreshOutcome) throws -> Output) async throws -> Output {
        let log = RefreshLogStore()
        do {
            let outcome = try await refresh(trigger)
            if trigger == .shortcut { WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.remainingData) }
            let output = try transform(outcome)
            log.append(trigger)
            return output
        } catch {
            log.append(trigger, error: error.localizedDescription)
            throw error
        }
    }
}
