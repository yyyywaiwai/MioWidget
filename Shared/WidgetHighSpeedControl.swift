import Foundation

nonisolated enum HighSpeedOperation: String, CaseIterable, Equatable, Sendable {
    case turnOn
    case turnOff
    case toggle

    func resolve(current: Bool) -> Bool {
        switch self {
        case .turnOn: true
        case .turnOff: false
        case .toggle: !current
        }
    }
}

extension TrafficSummary {
    func resolveShortcutLine(id: String?) throws -> (line: ServiceInfo, number: Int) {
        let trimmed = id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let targetID: String
        if trimmed.isEmpty {
            guard let first = serviceInfoList.first?.id, !first.isEmpty else { throw HighSpeedError.unavailable }
            targetID = first
        } else {
            targetID = trimmed
        }
        guard let line = switchableLine(id: targetID),
              let index = serviceInfoList.firstIndex(where: { $0.id == targetID }) else {
            throw HighSpeedError.unavailable
        }
        return (line, index + 1)
    }
}

struct WidgetHighSpeedControl: Equatable {
    enum Action: Equatable {
        case none
        case refresh
        case setHighSpeed(lineID: String, enabled: Bool)
    }

    let targetLineID: String
    let title: String
    let isOn: Bool
    let state: WidgetHighSpeedState
    let hasCredentials: Bool
    let isPreview: Bool

    var isRateLimited: Bool {
        if case .rateLimited = state { true } else { false }
    }

    init(snapshot: WidgetSnapshot?, date: Date, lineID: String?, hasCredentials: Bool = true) {
        self.hasCredentials = hasCredentials
        isPreview = false
        guard hasCredentials else {
            targetLineID = lineID ?? ""
            title = "高速通信"
            isOn = false
            state = .unavailable
            return
        }
        let service = snapshot?.highSpeedService(id: lineID)
        if let snapshot, let service {
            targetLineID = service.id
            title = "高速通信 · \(snapshot.shortLineName(for: service))"
            state = snapshot.highSpeedState(for: service.id, at: date)
        } else if snapshot?.services.isEmpty != false {
            targetLineID = lineID ?? ""
            title = "高速通信"
            state = snapshot?.isRefreshing(at: date) == true ? .refreshing : .unknown
        } else {
            targetLineID = lineID ?? ""
            title = "高速通信"
            state = .unavailable
        }
        switch state {
        case .current(let enabled):
            isOn = enabled
        case .rateLimited:
            isOn = service?.highSpeedEnabled ?? false
        case .refreshing:
            isOn = snapshot?.failedHighSpeedLineIDs?.contains(targetLineID) == true
                ? false : (service?.highSpeedEnabled ?? false)
        case .failed, .unknown, .unavailable:
            isOn = false
        }
    }

    static func preview(snapshot: WidgetSnapshot?, lineID: String?) -> Self {
        let title = if let snapshot, let service = snapshot.highSpeedService(id: lineID) {
            "高速通信 · \(snapshot.shortLineName(for: service))"
        } else {
            "高速通信"
        }
        return Self(targetLineID: lineID ?? "", title: title, isOn: false, state: .current(false),
                    hasCredentials: true, isPreview: true)
    }

    private init(targetLineID: String, title: String, isOn: Bool, state: WidgetHighSpeedState,
                 hasCredentials: Bool, isPreview: Bool) {
        self.targetLineID = targetLineID
        self.title = title
        self.isOn = isOn
        self.state = state
        self.hasCredentials = hasCredentials
        self.isPreview = isPreview
    }

    func valueText(for isOn: Bool) -> String {
        switch state {
        case .current:
            isOn ? "オン" : "オフ"
        case .rateLimited:
            isOn == self.isOn ? "切替制限中" : (isOn ? "オン" : "オフ")
        case .failed:
            isOn == self.isOn ? "切替エラー" : "再取得中"
        case .unknown:
            isOn == self.isOn ? "未取得" : "取得中"
        case .refreshing:
            "更新中"
        case .unavailable:
            hasCredentials ? "要設定" : "要ログイン"
        }
    }

    func symbol(for isOn: Bool) -> String {
        if isPreview { return "bolt.fill" }
        switch state {
        case .current:
            return isOn ? "bolt.fill" : "tortoise.fill"
        case .rateLimited:
            return isOn == self.isOn ? "hourglass" : (isOn ? "bolt.fill" : "tortoise.fill")
        case .failed:
            return isOn == self.isOn ? "exclamationmark.triangle.fill" : "arrow.clockwise"
        case .unknown:
            return "arrow.clockwise"
        case .refreshing:
            return "hourglass"
        case .unavailable:
            return "simcard"
        }
    }

    func statusText(for isOn: Bool) -> String {
        switch state {
        case .current:
            "\(title) \(isOn ? "オン" : "オフ")"
        case .rateLimited:
            isOn == self.isOn ? "切替制限中（1分以上空けて再試行）" : "\(title) \(isOn ? "オン" : "オフ")"
        case .failed:
            isOn == self.isOn ? "切替エラー（タップで再取得）" : "状態を再取得中"
        case .unknown:
            isOn == self.isOn ? "未取得（タップで取得）" : "状態を取得中"
        case .refreshing:
            "更新中"
        case .unavailable:
            hasCredentials ? "回線を選択してください" : "アプリでログインしてください"
        }
    }

    func actionHint(for isOn: Bool) -> String {
        switch state {
        case .current, .rateLimited:
            "\(title)を\(isOn ? "オン" : "オフ")にする"
        case .failed, .unknown:
            "高速通信の状態を再取得"
        case .refreshing:
            "更新中"
        case .unavailable:
            hasCredentials ? "コントロールを編集して回線を選択" : "アプリでログイン"
        }
    }

    static func action(forNewValue value: Bool, lineID: String, snapshot: WidgetSnapshot?,
                       hasCredentials: Bool, at date: Date) -> Action {
        guard hasCredentials else { return .none }
        guard let snapshot, !snapshot.services.isEmpty else {
            return snapshot?.isRefreshing(at: date) == true ? .none : .refresh
        }
        guard !lineID.isEmpty else { return .none }
        switch snapshot.highSpeedState(for: lineID, at: date) {
        case .current(let enabled):
            return enabled == !value ? .setHighSpeed(lineID: lineID, enabled: value) : .none
        case .failed, .unknown:
            return .refresh
        case .unavailable, .refreshing, .rateLimited:
            return .none
        }
    }
}
