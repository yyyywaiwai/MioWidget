import Foundation

/// 表示・再読込時にのみキャッシュを読み込み、JSON を整形する。
struct DebugToolsViewModel {
    typealias Cache = (title: String, updatedAt: Date?, text: String?)
    let caches: [Cache]
    let responses = DebugResponseStore.shared.load()
    let cookies: [HTTPCookie]

    init() {
        let payload = AppGroup.payload.load()
        let snapshot = AppGroup.snapshot.load()
        caches = [
            ("AggregatePayload", payload?.fetchedAt, payload.flatMap { DebugPrettyFormatter.prettyJSONString($0) }),
            ("WidgetSnapshot", snapshot?.fetchedAt, snapshot.flatMap { DebugPrettyFormatter.prettyJSONString($0) })
        ]
        let storage = HTTPCookieStorage.sharedCookieStorage(forGroupContainerIdentifier: AppGroup.identifier)
        cookies = (storage.cookies ?? []).sorted { ($0.name, $0.domain, $0.path) < ($1.name, $1.domain, $1.path) }
    }
}
