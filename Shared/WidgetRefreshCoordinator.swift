import Foundation

/// 同じ拡張プロセスの全ウィジェットで、自動更新の完了を待ってから共有キャッシュを読む。
actor WidgetRefreshCoordinator {
    static let shared = WidgetRefreshCoordinator()

    private let now: @Sendable () -> ContinuousClock.Instant
    private var retryAfter: ContinuousClock.Instant?
    private var inFlight: Task<Void, Never>?

    init(now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }) {
        self.now = now
    }

    // 手動更新失敗後の表示更新（reloadTimelines）でも直後に同じ通信を発行させない。
    func postponeAutomaticRetry() {
        retryAfter = now().advanced(by: .seconds(15))
    }

    // 変更前の取得結果で変更後のスナップショットを上書きさせない。
    func waitForAutomaticRefresh() async {
        await inFlight?.value
    }

    func refreshIfNeeded(_ operation: @escaping @Sendable () async throws -> Void) async {
        if let inFlight { return await inFlight.value }
        guard !Task.isCancelled else { return }
        if let retryAfter, now() < retryAfter { return }

        // 呼び出し元の1枚がキャンセルされても、ほかの構成が待つ取得は続ける。
        let task = Task {
            defer { inFlight = nil }
            do {
                try await operation()
                retryAfter = nil
            } catch {
                // 失敗時にはキャッシュの取得日時が進まないため、後続の自動更新だけを短時間抑える。
                postponeAutomaticRetry()
            }
        }
        inFlight = task
        await task.value
    }
}
