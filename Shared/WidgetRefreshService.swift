import Foundation

struct ShortcutHighSpeedResult: Equatable {
    let lineID: String
    let lineNumber: Int
    let enabled: Bool
    let changed: Bool
}

struct ShortcutSwitchFailure: Error {
    let lineID: String
    let underlying: Error
}

struct WidgetRefreshService {
    enum LoginSource { case gapiToken, gapiKeychain, gapiManual, mock }
    typealias RefreshOutcome = (payload: AggregatePayload, loginSource: LoginSource, json: String?)

    private let gapiClient = MyIIJmioAPIClient()
    private let debugStore = DebugResponseStore.shared

    func refresh(_ trigger: RefreshLogEntry.Trigger, manualCredentials: Credentials? = nil,
                 forceManualLogin: Bool = false, update: WidgetUpdate? = nil) async throws -> RefreshOutcome {
        debugStore.clear()
        let manualMock = manualCredentials?.isMock == true
        let stored = forceManualLogin || manualMock ? nil : try AppGroup.credentials.load()
        if forceManualLogin { clearSessionArtifacts() }
        if manualMock || stored?.isMock == true {
            if manualMock, let manualCredentials { try AppGroup.credentials.save(manualCredentials) }
            let sample = MockPayloadProvider.aggregatePayload(previous: AppGroup.payload.load())
            return await completeRefresh(sample, daily: sample.dailyUsage, source: .mock, trigger: trigger,
                                         accountID: MockPayloadProvider.credentials.mioId, update: update)
        }

        // 同日の履歴を再利用できるのはウィジェット自動更新だけ。
        let startedAt = Date()
        let previous = AppGroup.snapshot.load()
        let recentSwitch = previous?.highSpeedChangedAt.map { (0..<60).contains(startedAt.timeIntervalSince($0)) } ?? false
        let force = recentSwitch || (trigger != .appAutomatic && trigger != .widgetAutomatic)
        let cached = trigger == .widgetAutomatic ? AppGroup.payload.load() : nil
        let login: LoginSource = manualCredentials == nil ? .gapiKeychain : .gapiManual
        let (fetched, daily, source, accountID) = try await authenticated(manualCredentials ?? stored, force: forceManualLogin) { credentials in
            let source = credentials == nil ? .gapiToken : login
            let session = try await gapiClient.session(for: credentials)
            if let cached, PayloadRefreshPolicy.canReuseHistory(cached: cached, forceUpdate: force,
                needsFreshHistory: AppGroup.usageAlerts.load()?.needsFreshHistory == true) {
                let latest = try await gapiClient.fetchTop(session: session, forceUpdate: force)
                if let merged = PayloadRefreshPolicy.mergingTop(latest.top, dailyUsage: latest.dailyUsage, into: cached) {
                    return (merged, latest.dailyUsage, source, session.mioId)
                }
            }
            let full = try await gapiClient.fetchAll(session: session, forceUpdate: force)
            return (full, full.dailyUsage, source, session.mioId)
        }
        let switchedDuringFetch = (AppGroup.snapshot.load()?.highSpeedChangedAt ?? .distantPast) >= startedAt
        let payload = PayloadRefreshPolicy.retainingHistory(in: fetched, from: AppGroup.payload.load(),
                                                            beforeSwitch: switchedDuringFetch ? previous : nil)
        try Task.checkCancellation()
        if !forceManualLogin, try AppGroup.credentials.load() != stored { throw CancellationError() }
        if let manualCredentials, manualCredentials != stored { try AppGroup.credentials.save(manualCredentials) }
        let crossedMidnight = !UsageDateLabel.calendar.isDate(startedAt, inSameDayAs: Date())
        return await completeRefresh(payload, daily: daily, source: source, trigger: trigger, accountID: accountID,
                                     update: update, skipSwitch: switchedDuringFetch || crossedMidnight)
    }

    /// 利用量タブ専用。取得中に別プロセスが更新したキャッシュを巻き戻さない。
    func refreshUsageHistory() async throws -> AggregatePayload {
        guard let cached = AppGroup.payload.load() else { throw MyIIJmioAPIError.invalidResponse }
        let credentials = try AppGroup.credentials.load()
        let history: [DailyUsageService]
        if credentials?.isMock == true {
            history = MockPayloadProvider.aggregatePayload(includeHistory: true).dailyUsage
        } else {
            history = try await memberRequest(credentials) { try await $0.fetchThirtyDays(frontToken: $1) }
        }
        let normalized = try DailyUsageMerger.match(history: history, lines: cached.top.serviceInfoList)
        try Task.checkCancellation()
        guard var latest = AppGroup.payload.load(), PayloadRefreshPolicy.hasSameLines(latest.top, cached.top),
              try AppGroup.credentials.load() == credentials else { throw MemberSiteError.invalidSession }
        latest.thirtyDayUsage = normalized
        AppGroup.payload.save(latest)
        if let snapshot = WidgetSnapshot(payload: latest, fallback: AppGroup.snapshot.load(), update: .thirtyDays(Date())) {
            AppGroup.snapshot.save(snapshot)
        }
        return latest
    }

    @MainActor
    private func applyDailyLimit(_ limit: Int, payload: AggregatePayload, daily: [DailyUsageService],
                                 accountID: String, update: WidgetUpdate?) async -> (payload: AggregatePayload, alerts: [UsageAlert]) {
        guard let current = AppGroup.snapshot.load(), current.fetchedAt == payload.fetchedAt,
              !current.isRefreshing(at: Date()) || update?.activeSnapshot != nil else { return (payload, []) }
        let previous = DailyHighSpeedLimit.store.load() ?? DailyHighSpeedLimit()
        var history = previous
        let changes = history.changes(top: payload.top, freshDailyUsage: daily, limitMB: limit,
                                      accountID: accountID, now: Date())
        if history != previous { DailyHighSpeedLimit.store.save(history) }
        guard !changes.isEmpty, let active = update ?? WidgetUpdate() else { return (payload, []) }
        defer { if update == nil { active.finish() } }

        var result = payload
        var alerts: [UsageAlert] = []
        for change in changes {
            guard !Task.isCancelled, let snapshot = active.activeSnapshot, snapshot.fetchedAt == result.fetchedAt,
                  let line = snapshot.highSpeedService(id: change.lineID),
                  line.highSpeedEnabled == !change.enabled else { break }
            if let retryAfter = line.highSpeedRetryAfter, Date() < retryAfter { continue }
            do {
                result = try await setHighSpeed(enabled: change.enabled, lineID: change.lineID, update: active,
                                                automatic: change)
                if let alert = change.alert { alerts.append(alert) }
                RefreshLogStore().append(.dailyHighSpeedLimit)
            } catch is CancellationError {
                break
            } catch {
                if var latest = active.activeSnapshot {
                    latest.recordHighSpeedFailure(for: change.lineID, error: error, at: Date())
                    AppGroup.snapshot.save(latest)
                }
                RefreshLogStore().append(.dailyHighSpeedLimit, error: "回線\(change.lineNumber): \(HighSpeedError.message(for: error))")
            }
        }
        return (result, alerts)
    }

    private func cancelAutomaticRestore(lineID: String) {
        guard var history = DailyHighSpeedLimit.store.load() else { return }
        history.cancelRestore(lineID: lineID)
        DailyHighSpeedLimit.store.save(history)
    }

    func setHighSpeed(enabled: Bool, lineID: String, update: WidgetUpdate,
                      automatic: DailyHighSpeedLimit.Change? = nil) async throws -> AggregatePayload {
        guard let credentials = try AppGroup.credentials.load() else { throw WidgetRefreshError.missingCredentials }
        guard let cached = AppGroup.payload.load(),
              let line = cached.top.switchableLine(id: lineID) else { throw HighSpeedError.unavailable }
        if line.highSpeedEnabled == enabled {
            guard automatic == nil else { throw CancellationError() }
            cancelAutomaticRestore(lineID: lineID)
            return cached
        }

        func checkAutomaticChange(accountID: String) throws {
            guard let automatic else { return }
            guard automatic.accountID == accountID, automatic.serviceCode == line.serviceCode,
                  automatic.lineID == lineID, automatic.enabled == enabled,
                  Date() < automatic.resetAt, AppGroup.usageAlerts.load()?.dailyHighSpeedLimitMB == automatic.limitMB,
                  update.activeSnapshot?.highSpeedService(id: lineID)?.highSpeedEnabled == !enabled else {
                throw CancellationError()
            }
        }
        if credentials.isMock {
            try checkAutomaticChange(accountID: MockPayloadProvider.credentials.mioId)
        } else {
            try await authenticated(credentials) {
                let session = try await gapiClient.session(for: $0)
                guard try AppGroup.credentials.load() == credentials else { throw CancellationError() }
                guard update.activeSnapshot != nil else { throw HighSpeedError.unconfirmed }
                try checkAutomaticChange(accountID: session.mioId)
                try await gapiClient.setHighSpeed(enabled: enabled, line: line, session: session)
            }
        }
        // サーバーが切替を確定した後は、表示の更新が中断されても復帰対象を残す。
        guard try AppGroup.credentials.load() == credentials, var latest = AppGroup.payload.load(),
              latest.top.switchableLine(id: lineID)?.serviceCode == line.serviceCode,
              let index = latest.top.serviceInfoList.firstIndex(where: { $0.id == lineID }) else {
            throw HighSpeedError.unavailable
        }
        if let automatic {
            if AppGroup.usageAlerts.load()?.dailyHighSpeedLimitMB != nil {
                var history = DailyHighSpeedLimit.store.load() ?? DailyHighSpeedLimit()
                history.recordSuccess(automatic)
                DailyHighSpeedLimit.store.save(history)
            }
        } else {
            cancelAutomaticRestore(lineID: lineID)
        }
        // 送信後に別の更新が開始した場合、古い応答では共有キャッシュを更新しない。
        try Task.checkCancellation()
        guard let snapshot = update.activeSnapshot,
              latest.top.serviceInfoList[index].highSpeedEnabled == line.highSpeedEnabled else {
            throw HighSpeedError.unconfirmed
        }
        latest.top.serviceInfoList[index].highSpeedEnabled = enabled
        AppGroup.payload.save(latest)
        if let updated = WidgetSnapshot(payload: latest, fallback: snapshot, update: .highSpeed(lineID, Date())) {
            AppGroup.snapshot.save(updated)
        }
        return latest
    }

    func setHighSpeedFromShortcut(operation: HighSpeedOperation, lineID: String?,
                                  update: WidgetUpdate) async throws -> ShortcutHighSpeedResult {
        guard let credentials = try AppGroup.credentials.load() else { throw WidgetRefreshError.missingCredentials }
        let now = Date()
        let snapshot = update.activeSnapshot
        let hasFreshCache = AppGroup.payload.load() != nil
            && snapshot?.failedHighSpeedLineIDs?.isEmpty != false
            && snapshot?.services.isEmpty == false
            && [snapshot?.fetchedAt, snapshot?.highSpeedChangedAt].compactMap { $0 }.contains {
                (0..<60).contains(now.timeIntervalSince($0))
            }
        if !hasFreshCache {
            if credentials.isMock {
                if AppGroup.payload.load() == nil {
                    save(MockPayloadProvider.aggregatePayload(), trigger: .shortcutHighSpeed)
                }
            } else {
                let existing = AppGroup.payload.load()
                let (refreshed, daily) = try await authenticated(credentials) { auth in
                    if let existing {
                        let latest = try await gapiClient.fetchTop(credentials: auth, forceUpdate: true)
                        if let merged = PayloadRefreshPolicy.mergingTop(latest.top, dailyUsage: latest.dailyUsage, into: existing) {
                            return (PayloadRefreshPolicy.retainingHistory(in: merged, from: existing), latest.dailyUsage)
                        }
                    }
                    let full = try await gapiClient.fetchAll(credentials: auth, forceUpdate: true)
                    return (PayloadRefreshPolicy.retainingHistory(in: full, from: existing), full.dailyUsage)
                }
                try Task.checkCancellation()
                guard try AppGroup.credentials.load() == credentials,
                      let active = update.activeSnapshot else { throw HighSpeedError.unconfirmed }
                AppGroup.payload.save(refreshed)
                if let updatedSnapshot = WidgetSnapshot(payload: refreshed, fallback: active, update: .traffic(daily)) {
                    AppGroup.snapshot.save(updatedSnapshot)
                }
            }
        }
        guard let currentPayload = AppGroup.payload.load() else { throw HighSpeedError.unavailable }
        let (line, lineNumber) = try currentPayload.top.resolveShortcutLine(id: lineID)
        guard let currentEnabled = line.highSpeedEnabled else { throw HighSpeedError.unavailable }
        if let retryAfter = update.activeSnapshot?.highSpeedService(id: line.id)?.highSpeedRetryAfter, Date() < retryAfter {
            throw HighSpeedError.tooFrequent
        }
        let targetEnabled = operation.resolve(current: currentEnabled)
        if currentEnabled == targetEnabled {
            cancelAutomaticRestore(lineID: line.id)
            return ShortcutHighSpeedResult(lineID: line.id, lineNumber: lineNumber, enabled: targetEnabled, changed: false)
        }
        do {
            _ = try await setHighSpeed(enabled: targetEnabled, lineID: line.id, update: update)
            return ShortcutHighSpeedResult(lineID: line.id, lineNumber: lineNumber, enabled: targetEnabled, changed: true)
        } catch {
            throw ShortcutSwitchFailure(lineID: line.id, underlying: error)
        }
    }

    func fetchWebBilling() async throws -> BillSummaryResponse {
        let credentials = try AppGroup.credentials.load()
        if credentials?.isMock == true { return MockPayloadProvider.webBilling }
        return try await memberRequest(credentials) { try await $0.fetchBillSummary(frontToken: $1) }
    }

    func fetchBillDetail(entry: BillSummaryResponse.BillEntry, manualCredentials: Credentials?) async throws -> BillDetailResponse {
        if try manualCredentials?.isMock == true || AppGroup.credentials.load()?.isMock == true {
            guard let detail = MockPayloadProvider.billDetail(for: entry) else { throw MyIIJmioAPIError.invalidResponse }
            return detail
        }
        if entry.billNoList != nil {
            return try await memberRequest(AppGroup.credentials.load()) {
                try await $0.fetchBillDetail(frontToken: $1, entry: entry)
            }
        }
        if let detail = AppGroup.payload.load()?.billDetails[entry.id] { return detail }
        return try await authenticated(manualCredentials ?? AppGroup.credentials.load()) {
            try await gapiClient.fetchBillDetail(entry: entry, credentials: $0)
        }
    }

    private func memberRequest<T>(_ credentials: Credentials?,
                                  perform: (MemberSiteClient, String) async throws -> T) async throws -> T {
        let token = try await authenticated(credentials) {
            try await gapiClient.frontToken(session: gapiClient.session(for: $0))
        }
        let result = try await perform(MemberSiteClient(), token)
        try Task.checkCancellation()
        guard try AppGroup.credentials.load() == credentials else { throw CancellationError() }
        return result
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

    private func save(_ payload: AggregatePayload, trigger: RefreshLogEntry.Trigger,
                      update: WidgetSnapshot.UsageUpdate = .full) {
        AppGroup.payload.save(payload)
        if let snapshot = WidgetSnapshot(payload: payload, fallback: AppGroup.snapshot.load(), update: update) {
            let expiry = trigger == .widgetAutomatic ? nil : Date().addingTimeInterval(3)
            AppGroup.snapshot.save(snapshot.updatingSuccessUntil(expiry))
        } else {
            AppGroup.snapshot.clear()
        }
    }

    private func completeRefresh(_ payload: AggregatePayload, daily: [DailyUsageService], source: LoginSource,
                                 trigger: RefreshLogEntry.Trigger, accountID: String, update: WidgetUpdate?,
                                 skipSwitch: Bool = false) async -> RefreshOutcome {
        save(payload, trigger: trigger, update: .traffic(daily))
        var result = payload
        let settings = AppGroup.usageAlerts.load() ?? .default
        // 通知と自動切替にはキャッシュで補完する前の新しい値だけを渡す。
        var alerts = UsageAlert.candidates(payload: payload, freshDailyUsage: daily, settings: settings,
                                           accountID: accountID, now: Date())
        if !skipSwitch, let limit = settings.dailyHighSpeedLimitMB {
            let outcome = await applyDailyLimit(limit, payload: payload, daily: daily, accountID: accountID, update: update)
            result = outcome.payload
            // 同じ回線の日別通知より自動オフの通知を優先する。
            alerts.insert(contentsOf: outcome.alerts, at: 0)
        }
        if source != .mock {
            await UsageAlertNotifier.notify(alerts, settings: settings, accountID: accountID)
        }
        let text = DebugPrettyFormatter.prettyJSONString(result)
        if let text {
            debugStore.appendResponse(title: "AggregatePayload", path: "payload", category: .api,
                                      rawText: text, formattedText: text)
        }
        return (result, source, text)
    }

    func clearSessionArtifacts() {
        gapiClient.clearPersistedSession()
        AppGroup.payload.clear()
        AppGroup.snapshot.clear()
        DailyHighSpeedLimit.store.clear()
        debugStore.clear()
    }
}
