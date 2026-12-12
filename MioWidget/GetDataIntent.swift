import AppIntents
import Foundation

struct GetDataIntent: AppIntent {
    static var title: LocalizedStringResource { "データを取得" }
    static var description: IntentDescription {
        IntentDescription("IIJmioの最新データを取得し、残量・使用量・契約・請求情報をJSONテキストで返します。「入力から辞書を取得」で各項目を利用できます。ログインが必要です。使いすぎ通知はアラート設定に従います。")
    }
    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let json = try await WidgetRefreshService().refreshAndLog(.shortcut) { outcome in
            guard let text = outcome.json else { throw CocoaError(.coderInvalidValue) }
            return text
        }
        return .result(value: json)
    }
}
