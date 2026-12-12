import Foundation
import Observation
import WidgetKit

@Observable @MainActor
final class AppViewModel {
    var input = Credentials(mioId: "", password: "")
    private(set) var state = AppLoadState.ready
    private(set) var payload = AppGroup.payload.load() {
        didSet { displayPreferences.reconcileHomeLine(with: payload?.top) }
    }
    private(set) var hasStoredCredentials = false
    private var credentialFieldsHidden = false
    var accentColors = AccentColorSettings.load() {
        didSet {
            guard accentColors != oldValue else { return }
            AccentColorSettings.store.save(accentColors)
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.remainingData)
        }
    }
    var displayPreferences = DisplayPreferences.store.load() ?? .default {
        didSet { if displayPreferences != oldValue { DisplayPreferences.store.save(displayPreferences) } }
    }
    var usageAlertSettings = AppGroup.usageAlerts.load() ?? .default {
        didSet { if usageAlertSettings != oldValue { AppGroup.usageAlerts.save(usageAlertSettings) } }
    }

    private let service = WidgetRefreshService()
    private let coordinator = RefreshCoordinator<RefreshLogEntry.Trigger>()
    private var lastAutomaticRefresh: Date?

    init() {
        displayPreferences.reconcileHomeLine(with: payload?.top)
        updateLogin()
    }

    private var manualCredentials: Credentials? {
        var credentials = input
        credentials.mioId = input.mioId.trimmingCharacters(in: .whitespacesAndNewlines)
        return credentials.isComplete ? credentials : nil
    }

    var canSubmit: Bool { credentialFieldsHidden || manualCredentials != nil }

    private func updateLogin(after source: WidgetRefreshService.LoginSource? = nil) {
        let saved = try? AppGroup.credentials.load()
        hasStoredCredentials = saved != nil
        credentialFieldsHidden = source.map { $0 != .gapiManual } ?? hasStoredCredentials
        if source != .gapiToken, source != .gapiManual, let saved { input = saved }
    }

    func logout() throws {
        try AppGroup.credentials.delete()
        coordinator.cancel()
        lastAutomaticRefresh = nil
        input = Credentials(mioId: "", password: "")
        credentialFieldsHidden = false
        hasStoredCredentials = false
        payload = nil
        state = .ready
        service.clearSessionArtifacts()
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.remainingData)
    }

    func fetchBillDetail(for entry: BillSummaryResponse.BillEntry) async throws -> BillDetailResponse {
        try await service.fetchBillDetail(entry: entry, manualCredentials: credentialFieldsHidden ? nil : manualCredentials)
    }

    func triggerAutomaticRefreshIfNeeded() async {
        let now = Date()
        if let last = lastAutomaticRefresh, now.timeIntervalSince(last) < 600 { return }
        lastAutomaticRefresh = now
        await refresh(.appAutomatic)
    }

    func refreshManually() { Task { await refresh() } }

    func refreshUsageHistory() async {
        if payload == nil, case .failure = await refresh(.appAutomatic) { return }
        await refresh(.appUsageHistory)
    }

    @discardableResult
    func refresh(_ trigger: RefreshLogEntry.Trigger = .appManual) async -> Result<Void, Error> {
        await coordinator.run(trigger: trigger, canJoin: { trigger == .appAutomatic && $0 != .appUsageHistory }) {
            await self.performRefresh(trigger)
        }
    }

    private func performRefresh(_ trigger: RefreshLogEntry.Trigger) async -> Result<Void, Error> {
        let session = coordinator.generation
        guard trigger != .appUsageHistory || payload != nil else { return .failure(CancellationError()) }
        state = .loading
        do {
            if trigger == .appUsageHistory {
                let payload = try await service.refreshUsageHistory()
                try Task.checkCancellation()
                self.payload = payload
            } else {
                let manual = manualCredentials
                let changed = manual != nil && !credentialFieldsHidden && (try? AppGroup.credentials.load()) != manual
                let outcome = try await service.refresh(trigger, manualCredentials: manual, forceManualLogin: changed)
                try Task.checkCancellation()
                payload = outcome.payload
                updateLogin(after: outcome.loginSource)
            }
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.remainingData)
            state = .ready
            RefreshLogStore().append(trigger)
            return .success(())
        } catch {
            // ログアウトした場合は直前の状態も復元しない。
            guard coordinator.generation == session else { return .failure(CancellationError()) }
            if error.isRefreshCancellation {
                if !canSubmit { payload = nil }
                state = .ready
            } else {
                state = .failed(error.localizedDescription)
                RefreshLogStore().append(trigger, error: error.localizedDescription)
            }
            return .failure(error)
        }
    }
}
