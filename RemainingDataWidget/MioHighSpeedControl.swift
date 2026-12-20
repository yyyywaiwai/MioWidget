import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct MioHighSpeedControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: WidgetKind.highSpeedControl,
                                      provider: HighSpeedControlProvider()) { control in
            ControlWidgetToggle(control.title, isOn: control.isOn,
                                action: SetControlHighSpeedIntent(lineID: control.targetLineID)) { isOn in
                Label(control.valueText(for: isOn), systemImage: control.symbol(for: isOn))
                    .controlWidgetActionHint("\(control.actionHint(for: isOn))")
                    .controlWidgetStatus("\(control.statusText(for: isOn))")
            }
            .tint(control.isRateLimited ? .orange : .green)
            .privacySensitive()
        }
        .displayName("IIJmio 高速通信")
        .description("選んだ回線の高速通信をコントロールセンターでオン・オフできます。")
    }
}

@available(iOS 18.0, *)
private struct HighSpeedControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: HighSpeedControlConfigurationIntent) -> WidgetHighSpeedControl {
        WidgetHighSpeedControl.preview(snapshot: AppGroup.snapshot.load(), lineID: configuration.lineID)
    }

    func currentValue(configuration: HighSpeedControlConfigurationIntent) async throws -> WidgetHighSpeedControl {
        let hasCredentials = (try? AppGroup.credentials.load()) != nil
        let snapshot = await loadSnapshot(hasCredentials: hasCredentials)
        return WidgetHighSpeedControl(snapshot: snapshot, date: Date(),
                                      lineID: configuration.lineID, hasCredentials: hasCredentials)
    }

    private func loadSnapshot(hasCredentials: Bool) async -> WidgetSnapshot? {
        guard hasCredentials else { return nil }
        if let cached = AppGroup.snapshot.load(), cached.canSkipControlRefresh(at: Date()) { return cached }
        await WidgetRefreshCoordinator.shared.refreshIfNeeded {
            guard AppGroup.snapshot.load()?.canSkipControlRefresh(at: Date()) != true else { return }
            _ = try await WidgetRefreshService().refreshAndLog(.widgetAutomatic)
        }
        return AppGroup.snapshot.load()
    }
}
