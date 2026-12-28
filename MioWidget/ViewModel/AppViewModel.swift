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
    private(set) var isMock = false
    var usesWebBilling = false
    private(set) var webBill: BillSummaryResponse?
    var billingRequest: AppRefreshRequest { usesWebBilling ? .webBilling : .manual }
    private var credentialFieldsHidden = false
    var accentColors = AccentColorSettings.load() {
        didSet {
            guard accentColors != oldValue else { return }
            AccentColorSettings.store.save(accentColors)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
    var displayPreferences = DisplayPreferences.store.load() ?? .default {
        didSet {
            guard displayPreferences != oldValue else { return }
            DisplayPreferences.store.save(displayPreferences)
            if displayPreferences.showsWidgetHighSpeedToggle != oldValue.showsWidgetHighSpeedToggle {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.remainingData)
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.announcements)
            }
        }
    }
    var usageAlertSettings = AppGroup.usageAlerts.load() ?? .default {
        didSet {
            guard usageAlertSettings != oldValue else { return }
            AppGroup.usageAlerts.save(usageAlertSettings)
            if usageAlertSettings.dailyHighSpeedLimitMB == nil { DailyHighSpeedLimit.store.clear() }
        }
    }
    /// nil のときは内蔵の既定値を使う。
    private(set) var gapiAppVersionOverride = GAPIAppVersion.savedOverride
    var gapiAppVersion: String { gapiAppVersionOverride ?? GAPIAppVersion.defaultValue }

    private let service = WidgetRefreshService()
    private let coordinator = RefreshCoordinator<AppRefreshRequest>()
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
        isMock = source == .mock || saved?.isMock == true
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
        isMock = false
        usesWebBilling = false
        webBill = nil
        usageAlertSettings.isHighSpeedAutoOffEnabled = false
        payload = nil
        state = .ready
        service.clearSessionArtifacts()
        WidgetUpdate.reloadAll()
    }

    /// nil・不正な値・既定値と同じ値を渡すと既定値に戻す。次回ログインから反映される。
    func setGAPIAppVersion(_ version: String?) {
        GAPIAppVersion.saveOverride(version)
        gapiAppVersionOverride = GAPIAppVersion.override(for: version)
    }

    func fetchBillDetail(for entry: BillSummaryResponse.BillEntry) async throws -> BillDetailResponse {
        try await service.fetchBillDetail(entry: entry, manualCredentials: credentialFieldsHidden ? nil : manualCredentials)
    }

    func triggerAutomaticRefreshIfNeeded() async {
        // 通信を省略する場合も、ウィジェットで変更した高速通信の設定は反映する。
        if !state.isLoading, let shared = AppGroup.payload.load() { payload = shared }
        let now = Date()
        if let last = lastAutomaticRefresh, now.timeIntervalSince(last) < 600 { return }
        lastAutomaticRefresh = now
        await refresh(.automatic)
    }

    func refreshManually() { Task { await refresh() } }

    @discardableResult
    func refresh(_ request: AppRefreshRequest = .manual) async -> Result<Void, Error> {
        await coordinator.run(trigger: request, canJoin: request.canJoin) {
            await self.performRefresh(request)
        }
    }

    private func performRefresh(_ request: AppRefreshRequest) async -> Result<Void, Error> {
        let session = coordinator.generation
        let trigger = request.logTrigger
        var speedUpdate: WidgetUpdate?
        var failedSwitch: (lineID: String, error: Error)?
        defer { speedUpdate?.finish(failedSwitch: failedSwitch) }
        state = .loading(request)
        do {
            let updated: AggregatePayload?
            var loginSource: WidgetRefreshService.LoginSource?
            switch request {
            case .webBilling:
                let summary = try await service.fetchWebBilling()
                try Task.checkCancellation()
                webBill = summary
                updated = nil
            case .history:
                guard payload != nil else { throw CancellationError() }
                updated = try await service.refreshUsageHistory()
            case .highSpeed(let lineID, let enabled):
                guard let update = WidgetUpdate() else { throw HighSpeedError.updating }
                speedUpdate = update
                updated = try await service.setHighSpeed(enabled: enabled, lineID: lineID, update: update)
            case .automatic, .manual:
                let manual = manualCredentials
                let changed = manual != nil && !credentialFieldsHidden && (try? AppGroup.credentials.load()) != manual
                if changed {
                    webBill = nil
                    usesWebBilling = false
                }
                let outcome = try await service.refresh(trigger, manualCredentials: manual, forceManualLogin: changed)
                updated = outcome.payload
                loginSource = outcome.loginSource
            }
            try Task.checkCancellation()
            if let updated {
                payload = updated
                // 切り替え時は WidgetUpdate.finish() が更新中の表示も含めて再描画する。
                if speedUpdate == nil { WidgetUpdate.reloadAll() }
            }
            if let loginSource { updateLogin(after: loginSource) }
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
                if case .highSpeed(let lineID, _) = request { failedSwitch = (lineID, error) }
                state = .failure(for: request, error: error)
                RefreshLogStore().append(trigger, error: error.localizedDescription)
            }
            return .failure(error)
        }
    }
}

private extension AppRefreshRequest {
    var logTrigger: RefreshLogEntry.Trigger {
        switch self {
        case .automatic: .appAutomatic
        case .manual: .appManual
        case .history: .appUsageHistory
        case .webBilling: .appWebBilling
        case .highSpeed: .appHighSpeed
        }
    }
}
