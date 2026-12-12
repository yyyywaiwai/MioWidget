import Foundation

enum AppGroup {
    static let identifier = "group.jp.yyyywaiwai.miowidgetgroup"
    static let userDefaults = UserDefaults(suiteName: identifier)
    static let keychainAccessGroup = (Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String)
        .map { $0 + "jp.yyyywaiwai.MioWidget" }

    static let payload = DefaultsStore<AggregatePayload>("gapi.payload.v2", sharedOnly: true, iso8601: true)
    static let snapshot = DefaultsStore<WidgetSnapshot>("gapi.widget.snapshot.v2", sharedOnly: true)
    static let usageAlerts = DefaultsStore<UsageAlertSettings>("usageAlert.settings.v1")
}

/// 設定は標準領域にフォールバック可。共有キャッシュは App Group のみに保存する。
struct DefaultsStore<Value: Codable> {
    private let key: String
    private let defaults: UserDefaults?
    private let iso8601: Bool

    init(_ key: String, sharedOnly: Bool = false, iso8601: Bool = false) {
        self.key = key
        defaults = AppGroup.userDefaults ?? (sharedOnly ? nil : .standard)
        self.iso8601 = iso8601
    }

    func load() -> Value? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        let decoder = JSONDecoder()
        if iso8601 { decoder.dateDecodingStrategy = .iso8601 }
        return try? decoder.decode(Value.self, from: data)
    }

    func save(_ value: Value) {
        let encoder = JSONEncoder()
        if iso8601 { encoder.dateEncodingStrategy = .iso8601 }
        if let data = try? encoder.encode(value) { defaults?.set(data, forKey: key) }
    }

    func clear() { defaults?.removeObject(forKey: key) }
}
