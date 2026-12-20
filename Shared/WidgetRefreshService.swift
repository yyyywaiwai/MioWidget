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
                 forceManualLogin: Bool = false) async throws -> RefreshOutcome {
        debugStore.clear()
        let manualMock = manualCredentials?.isMock == true
        let stored = forceManualLogin || manualMock ? nil : try AppGroup.credentials.load()
        if forceManualLogin { clearSessionArtifacts() }
        if manualMock || stored?.isMock == true {
            if manualMock, let manualCredentials { try AppGroup.credentials.save(manualCredentials) }
            let sample = MockPayloadProvider.aggregatePayload(previous: AppGroup.payload.load())
            return save(sample, source: .mock, trigger: trigger)
        }

        // 同日の履歴を再利用できるのはウィジェット自動更新だけ。
        let startedAt = Date()
        let previous = AppGroup.snapshot.load()
        let recentSwitch = previous?.highSpeedChangedAt.map { (0..<60).contains(startedAt.timeIntervalSince($0)) } ?? false
        let force = recentSwitch || (trigger != .appAutomatic && trigger != .widgetAutomatic)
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
        let switchedDuringFetch = (AppGroup.snapshot.load()?.highSpeedChangedAt ?? .distantPast) >= startedAt
        let payload = PayloadRefreshPolicy.retainingHistory(in: fetched, from: AppGroup.payload.load(),
                                                            beforeSwitch: switchedDuringFetch ? previous : nil)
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

    func setHighSpeed(enabled: Bool, lineID: String, update: WidgetUpdate) async throws -> AggregatePayload {
        guard let credentials = try AppGroup.credentials.load() else { throw WidgetRefreshError.missingCredentials }
        guard let cached = AppGroup.payload.load(),
              let line = cached.top.switchableLine(id: lineID) else { throw HighSpeedError.unavailable }
        if line.highSpeedEnabled == enabled { return cached }

        if !credentials.isMock {
            try await authenticated(credentials) {
                let session = try await gapiClient.session(for: $0)
                guard try AppGroup.credentials.load() == credentials else { throw CancellationError() }
                guard update.activeSnapshot != nil else { throw HighSpeedError.unconfirmed }
                try await gapiClient.setHighSpeed(enabled: enabled, line: line, session: session)
            }
        }
        // 応答で回線と変更後の状態を確認してから該当回線だけ更新。利用量の取得時刻は進めない。
        try Task.checkCancellation()
        guard try AppGroup.credentials.load() == credentials, var latest = AppGroup.payload.load(),
              latest.top.switchableLine(id: lineID)?.serviceCode == line.serviceCode,
              let index = latest.top.serviceInfoList.firstIndex(where: { $0.id == lineID }) else {
            throw HighSpeedError.unavailable
        }
        // 送信後に別の更新が開始した場合、古い応答では共有キャッシュを更新しない。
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
                    _ = save(MockPayloadProvider.aggregatePayload(), source: .mock, trigger: .shortcutHighSpeed)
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
        AppGroup.payload.clear()
        AppGroup.snapshot.clear()
        debugStore.clear()
    }
}
