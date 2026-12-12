import SwiftUI

struct UsageServiceCard<Entry: UsageEntry>: View {
    let service: UsageService<Entry>
    let line: TrafficSummary.ServiceInfo?
    let lineNumber: Int?
    let period: UsageChartDefault
    let maximum: Double
    let accentColors: AccentColorSettings
    let alerts: UsageAlertSettings
    let preferences: DisplayPreferences
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            header
            Divider()
            if service.entries.isEmpty {
                Text("利用量のデータがありません").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(service.entries) { entry in
                    let warning = period.exceedsThreshold(entry, settings: alerts)
                    UsageEntryRow(entry: entry, showsLowSpeed: preferences.showsLowSpeedUsage,
                                  maximum: maximum, palette: warning ? accentColors.usageAlertWarning : accentColors[period],
                                  exceedsThreshold: warning)
                }
            }
        }
        .padding(AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private var header: some View {
        let layout = dynamicTypeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.sm))
            : AnyLayout(HStackLayout(spacing: AppSpacing.sm))
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ServiceLineHeader(number: lineNumber, phone: line?.phoneNo,
                              hidePhoneOnScreenshot: preferences.hidePhoneOnScreenshot,
                              colors: accentColors[period].chartGradient)
            layout {
                Group {
                    if let line {
                        Text(line.displayPlanName)
                    } else {
                        // 回線情報がない場合、電話番号はどちらのフィールドにも入り得る。
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            protectedText(service.titlePrimary)
                            if let detail = service.titleDetail { protectedText(detail) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(preferences.showsLowSpeedUsage ? "高速＋低速" : "高速通信")
            }
            .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func protectedText(_ text: String) -> some View {
        ScreenshotProtectedText(text: text, foregroundStyle: .secondary, isProtected: preferences.hidePhoneOnScreenshot)
    }
}
