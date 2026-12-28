import AppIntents

@available(iOS 18.0, *)
struct SetControlHighSpeedIntent: SetValueIntent {
    static var title: LocalizedStringResource { "高速通信を切り替える" }
    static var isDiscoverable: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    @Parameter(title: "対象回線") var lineID: String
    @Parameter(title: "高速通信") var value: Bool

    init() {}

    init(lineID: String) {
        self.lineID = lineID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let hasCredentials = (try? AppGroup.credentials.load()) != nil
        let action = WidgetHighSpeedControl.action(forNewValue: value, lineID: lineID,
                                                   snapshot: AppGroup.snapshot.load(),
                                                   hasCredentials: hasCredentials, at: Date())
        switch action {
        case .setHighSpeed(let targetID, let enabled):
            _ = await WidgetHighSpeedSwitchOutcome.perform(lineID: targetID, enabled: enabled, trigger: .controlHighSpeed)
        case .refresh:
            guard let update = WidgetUpdate() else { return .result() }
            defer { update.finish() }
            do {
                try await WidgetRefreshService().refreshAndLog(.widgetManual, update: update)
            } catch {
                await WidgetRefreshCoordinator.shared.postponeAutomaticRetry()
            }
        case .none:
            break
        }
        return .result()
    }
}
