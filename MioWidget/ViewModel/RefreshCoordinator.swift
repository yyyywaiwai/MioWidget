import Foundation

/// SwiftUI の呼び出し元から独立したタスクで更新を直列化する。
@MainActor
final class RefreshCoordinator<Trigger: Equatable> {
    typealias Outcome = Result<Void, Error>
    private var inFlight: (trigger: Trigger, task: Task<Outcome, Never>)?
    private(set) var generation = UUID()

    func run(trigger: Trigger, canJoin: (Trigger) -> Bool,
             operation: @escaping @MainActor () async -> Outcome) async -> Outcome {
        let session = generation
        let cancelled = Outcome.failure(CancellationError())
        while let current = inFlight {
            let result = await current.task.value
            guard generation == session else { return cancelled }
            if current.trigger == trigger || canJoin(current.trigger) { return result }
        }
        guard !Task.isCancelled else { return cancelled }

        let task = Task { @MainActor [weak self] in
            guard self?.generation == session, !Task.isCancelled else { return cancelled }
            // 同じ世代では完了まで次のタスクは開始しない。ログアウト後の新タスクには触れない。
            defer { if self?.generation == session { self?.inFlight = nil } }
            return await operation()
        }
        inFlight = (trigger, task)
        let result = await task.value
        return generation == session ? result : cancelled
    }

    func cancel() {
        generation = UUID()
        inFlight?.task.cancel()
        inFlight = nil
    }
}

extension Error {
    var isRefreshCancellation: Bool {
        if Task.isCancelled || self is CancellationError { return true }
        var current: NSError? = self as NSError
        while let cause = current {
            if cause.domain == NSURLErrorDomain, cause.code == NSURLErrorCancelled { return true }
            current = cause.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }
}
