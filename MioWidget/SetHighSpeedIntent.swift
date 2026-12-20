import AppIntents
import Foundation

nonisolated extension HighSpeedOperation: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "動作" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [
            .turnOn: "オンにする",
            .turnOff: "オフにする",
            .toggle: "切り替える（反転）"
        ]
    }
}

struct ShortcutHighSpeedLineOptions: DynamicOptionsProvider {
    func results() async throws -> IntentItemCollection<String> {
        let items: [IntentItem<String>]
        if let services = AppGroup.snapshot.load()?.services, !services.isEmpty {
            items = services.filter { !$0.id.isEmpty }.map { service in
                let suffix = service.phoneSuffix.map { "（末尾\($0)）" } ?? ""
                return IntentItem(service.id, title: "回線\(service.number)\(suffix)", subtitle: "\(service.serviceName)")
            }
        } else {
            let lines = AppGroup.payload.load()?.top.serviceInfoList ?? []
            items = lines.enumerated().compactMap { index, line in
                guard !line.id.isEmpty else { return nil }
                let suffix = line.phoneSuffix.map { "（末尾\($0)）" } ?? ""
                return IntentItem(line.id, title: "回線\(index + 1)\(suffix)", subtitle: "\(line.displayPlanName)")
            }
        }
        return IntentItemCollection(sections: [
            IntentItemSection("高速通信を切り替える回線（未指定時は回線1）", items: items)
        ])
    }

    func defaultResult() async -> String? {
        AppGroup.snapshot.load()?.highSpeedService(id: nil)?.id
            ?? AppGroup.payload.load()?.top.serviceInfoList.first(where: { !$0.id.isEmpty })?.id
    }
}

struct SetHighSpeedIntent: AppIntent {
    static var title: LocalizedStringResource { "高速通信を切り替える" }
    static var description: IntentDescription {
        IntentDescription("指定した回線（未指定時は回線1）の高速通信をオン・オフ、または反転します。事前にアプリでログインしてください。")
    }
    static var openAppWhenRun: Bool { false }

    @Parameter(title: "動作", default: .toggle)
    var operation: HighSpeedOperation

    @Parameter(title: "対象回線", optionsProvider: ShortcutHighSpeedLineOptions())
    var lineID: String?

    static var parameterSummary: some ParameterSummary {
        Summary("高速通信を\(\.$operation)") {
            \.$lineID
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        await WidgetRefreshCoordinator.shared.waitForAutomaticRefresh()
        guard let update = WidgetUpdate() else {
            let message = HighSpeedError.message(for: HighSpeedError.updating)
            RefreshLogStore().append(.shortcutHighSpeed, error: message)
            throw ShortcutHighSpeedError(message: message)
        }
        var failedSwitch: (lineID: String, error: Error)?
        defer { update.finish(failedSwitch: failedSwitch) }

        do {
            let result = try await WidgetRefreshService().setHighSpeedFromShortcut(
                operation: operation, lineID: lineID, update: update
            )
            RefreshLogStore().append(.shortcutHighSpeed)
            let stateText = result.enabled ? "オン" : "オフ"
            let dialog = result.changed
                ? "回線\(result.lineNumber)の高速通信を\(stateText)にしました。"
                : "回線\(result.lineNumber)の高速通信はすでに\(stateText)です。"
            return .result(value: result.enabled, dialog: "\(dialog)")
        } catch let failure as ShortcutSwitchFailure {
            failedSwitch = (failure.lineID, failure.underlying)
            let message = HighSpeedError.message(for: failure.underlying)
            RefreshLogStore().append(.shortcutHighSpeed, error: failure.underlying.localizedDescription)
            throw ShortcutHighSpeedError(message: message)
        } catch {
            let message = HighSpeedError.message(for: error)
            RefreshLogStore().append(.shortcutHighSpeed, error: error.localizedDescription)
            throw ShortcutHighSpeedError(message: message)
        }
    }
}

private struct ShortcutHighSpeedError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
