import Foundation

struct WidgetRefreshService {
    enum LoginSource { case gapiToken, gapiKeychain, gapiManual, mock }
    typealias RefreshOutcome = (payload: AggregatePayload, loginSource: LoginSource, json: String?)

    private let gapiClient = MyIIJmioAPIClient()
    private let dailyClient = ThirtyDayUsageClient()
    private let debugStore = DebugResponseStore.shared

    func refresh(_ trigger: RefreshLogEntry.Trigger, manualCredentials: Credentials? = nil,
                 forceManualLogin: Bool = false) async throws -> RefreshOutcome {
        debugStore.clear()
        let manualMock = manualCredentials?.isMock == true
        let stored = forceManualLogin || manualMock ? nil : try AppGroup.credentials.load()
        if manualMock || stored?.isMock == true {
            if manualMock, let manualCredentials { try? AppGroup.credentials.save(manualCredentials) }
            return save(MockPayloadProvider.aggregatePayload(), source: .mock, trigger: trigger)
        }
        if forceManualLogin { clearSessionArtifacts() }

        // 同日の履歴を再利用できるのはウィジェット自動更新だけ。
        let force = trigger != .appAutomatic && trigger != .widgetAutomatic
        let cached = trigger == .widgetAutomatic ? AppGroup.payload.load() : nil
        let login: LoginSource = manualCredentials == nil ? .gapiKeychain : .gapiManual
        let (fetched, daily, source) = try await authenticated(manualCredentials ?? stored, force: forceManualLogin) { credentials in
            let source = credentials == nil ? .gapiToken : login
            if let cached, PayloadRefreshPolicy.canReuseHistory(cached: cached, forceUpdate: force,
                needsFreshMonthlyUsage: AppGroup.usageAlerts.load()?.needsFreshMonthlyUsage == true) {
                let latest = try await gapiClient.fetchTop(credentials: credentials, forceUpdate: force)
                if let merged = PayloadRefreshPolicy.mergingTop(latest.top, dailyUsage: latest.dailyUsage, into: cached) {
                    return (merged, latest.dailyUsage, source)
                }
            }
            let full = try await gapiClient.fetchAll(credentials: credentials, forceUpdate: force)
            return (full, full.dailyUsage, source)
        }
        let payload = PayloadRefreshPolicy.retainingHistory(in: fetched, from: AppGroup.payload.load())
        try Task.checkCancellation()
        if !forceManualLogin, try AppGroup.credentials.load() != stored { throw CancellationError() }
        if let manualCredentials, manualCredentials != stored { try AppGroup.credentials.save(manualCredentials) }
        let result = save(payload, source: source, trigger: trigger, update: .traffic(daily))
        // 通知にはキャッシュとマージする前の新しい値だけを渡す。
        if let accountID = try? AppGroup.session.load()?.mioId {
            await UsageAlertNotifier.notify(payload: payload, freshDailyUsage: daily, accountID: accountID)
        }
        return result
    }

    /// 利用量タブ専用。取得中に別プロセスが更新したキャッシュを巻き戻さない。
    func refreshUsageHistory() async throws -> AggregatePayload {
        guard let cached = AppGroup.payload.load() else { throw MyIIJmioAPIError.invalidResponse }
        let credentials = try AppGroup.credentials.load()
        if credentials?.isMock == true { return cached }
        debugStore.clear()
        let history = try await dailyClient.fetchThirtyDays(retryingWith: credentials)
        let normalized = try DailyUsageMerger.match(history: history, lines: cached.top.serviceInfoList)
        try Task.checkCancellation()
        guard var latest = AppGroup.payload.load(), PayloadRefreshPolicy.hasSameLines(latest.top, cached.top),
              try AppGroup.credentials.load() == credentials else { throw ThirtyDayUsageError.invalidSession }
        latest.thirtyDayUsage = normalized
        AppGroup.payload.save(latest)
        if let snapshot = WidgetSnapshot(payload: latest, fallback: AppGroup.snapshot.load(), update: .thirtyDays(Date())) {
            AppGroup.snapshot.save(snapshot)
        }
        return latest
    }

    func fetchBillDetail(entry: BillSummaryResponse.BillEntry, manualCredentials: Credentials?) async throws -> BillDetailResponse {
        if try manualCredentials?.isMock == true || AppGroup.credentials.load()?.isMock == true {
            guard let detail = MockPayloadProvider.billDetail(for: entry) else { throw MyIIJmioAPIError.invalidResponse }
            return detail
        }
        if let detail = AppGroup.payload.load()?.billDetails[entry.id] { return detail }
        return try await authenticated(manualCredentials ?? AppGroup.credentials.load()) {
            try await gapiClient.fetchBillDetail(entry: entry, credentials: $0)
        }
    }

    private func authenticated<T>(_ fallback: @autoclosure () throws -> Credentials?, force: Bool = false,
                                  request: (Credentials?) async throws -> T) async throws -> T {
        if !force {
            do { return try await request(nil) }
            catch where gapiClient.isAuthenticationError(error) {
                try Task.checkCancellation()
                gapiClient.clearPersistedSession()
            }
        }
        guard let credentials = try fallback() else { throw WidgetRefreshError.missingCredentials }
        return try await request(credentials)
    }

    private func save(_ payload: AggregatePayload, source: LoginSource, trigger: RefreshLogEntry.Trigger,
                      update: WidgetSnapshot.UsageUpdate = .full) -> RefreshOutcome {
        AppGroup.payload.save(payload)
        if let snapshot = WidgetSnapshot(payload: payload, fallback: AppGroup.snapshot.load(), update: update) {
            let expiry = trigger == .widgetAutomatic ? nil : Date().addingTimeInterval(3)
            AppGroup.snapshot.save(snapshot.updatingSuccessUntil(expiry))
        } else {
            AppGroup.snapshot.clear()
        }
        let text = DebugPrettyFormatter.prettyJSONString(payload)
        if let text {
            debugStore.appendResponse(title: "AggregatePayload", path: "payload", category: .api,
                                      rawText: text, formattedText: text)
        }
        return (payload, source, text)
    }

    func clearSessionArtifacts() {
        gapiClient.clearPersistedSession()
        dailyClient.clearPersistedSession()
        AppGroup.payload.clear()
        AppGroup.snapshot.clear()
    }
}
