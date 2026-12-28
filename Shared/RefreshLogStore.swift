import Foundation

struct RefreshLogEntry: Codable, Identifiable {
    enum Trigger: String, Codable {
        case widgetAutomatic, widgetManual, appAutomatic, appManual, appUsageHistory
        case dailyHighSpeedLimit
        case appWebBilling, appHighSpeed, widgetHighSpeed, controlHighSpeed, shortcutHighSpeed, shortcut, usageAlert

        var displayName: String {
            switch self {
            case .widgetAutomatic: "ウィジェット自動"
            case .widgetManual: "ウィジェット手動"
            case .appAutomatic: "アプリ自動"
            case .appManual: "アプリ手動"
            case .appUsageHistory: "利用量タブ（30日表）"
            case .appWebBilling: "請求（会員サイト）"
            case .appHighSpeed: "高速通信（アプリ）"
            case .dailyHighSpeedLimit: "高速通信（自動切替）"
            case .widgetHighSpeed: "高速通信（ウィジェット）"
            case .controlHighSpeed: "高速通信（コントロール）"
            case .shortcutHighSpeed: "高速通信（ショートカット）"
            case .shortcut: "ショートカット"
            case .usageAlert: "使いすぎ通知"
            }
        }
    }

    enum Result: String, Codable {
        case success, failure
        var displayName: String { self == .success ? "成功" : "失敗" }
    }

    let id: UUID
    let date: Date
    let trigger: Trigger
    let result: Result
    let message: String?
}

struct RefreshLogStore {
    private let store = DefaultsStore<[RefreshLogEntry]>("widget.refresh.logs.v1")

    func load() -> [RefreshLogEntry] { store.load() ?? [] }
    func clear() { store.clear() }

    func append(_ trigger: RefreshLogEntry.Trigger, error: String? = nil) {
        let message = error?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let entry = RefreshLogEntry(id: UUID(), date: Date(), trigger: trigger, result: error == nil ? .success : .failure,
                                    message: message.isEmpty ? nil : String(message.prefix(200)))
        store.save([entry] + load().prefix(49))
    }
}
