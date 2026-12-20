import Foundation

/// 高速通信の変更は同じ回線・同じ設定値の要求だけをまとめる。
enum AppRefreshRequest: Equatable {
    case automatic, manual, history, webBilling
    case highSpeed(lineID: String, enabled: Bool)

    func canJoin(_ running: Self) -> Bool {
        self == .automatic && running == .manual
    }
}

enum AppLoadState {
    case ready, loading(AppRefreshRequest), failed(String, id: UUID = UUID())
    case highSpeedFailed(String, id: UUID = UUID())

    static func failure(for request: AppRefreshRequest, error: Error) -> Self {
        switch request {
        case .history: .failed("30日表の取得：\(error.localizedDescription)")
        case .webBilling: .failed("会員サイトの請求：\(error.localizedDescription)")
        case .highSpeed: .highSpeedFailed(HighSpeedError.message(for: error))
        case .automatic, .manual: .failed(error.localizedDescription)
        }
    }

    var isLoading: Bool { if case .loading = self { true } else { false } }
    var isLoadingHistory: Bool { if case .loading(.history) = self { true } else { false } }
    var isLoadingWebBilling: Bool { if case .loading(.webBilling) = self { true } else { false } }
    var errorID: UUID? {
        switch self {
        case .failed(_, let id), .highSpeedFailed(_, let id): id
        case .ready, .loading: nil
        }
    }

    var highSpeedErrorMessage: String? {
        if case .highSpeedFailed(let message, _) = self { message } else { nil }
    }

    func pendingHighSpeed(for lineID: String) -> Bool? {
        guard case .loading(.highSpeed(let id, let enabled)) = self, id == lineID else { return nil }
        return enabled
    }
}
