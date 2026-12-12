import SwiftUI

struct UsageServiceCard<Entry: UsageEntry>: View {
    let service: UsageService<Entry>
    let period: UsageChartDefault
    let accentColors: AccentColorSettings
    let alerts: UsageAlertSettings
    let preferences: DisplayPreferences

    var body: some View {
        let colors = accentColors[period].chartGradient
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            ScreenshotProtectedText(text: service.titlePrimary, isProtected: preferences.hidePhoneOnScreenshot)
                .fontWeight(.bold).fontDesign(.rounded)
                .serviceIcon("simcard.fill", size: 12, color: LinearGradient(diagonal: colors), heading: true)
            if let detail = service.titleDetail {
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(service.entries) { entry in
                    let alert = period.exceedsThreshold(entry.total, settings: alerts)
                    UsageEntryRow(entry: entry, showsLowSpeed: preferences.showsLowSpeedUsage,
                                  warningColor: alert ? accentColors.usageAlertWarning.previewSymbolColor : nil)
                    if entry.id != service.entries.last?.id { Divider().opacity(0.5) }
                }
            }
        }
        .padding(AppSpacing.lg)
        .cardSurface(cornerRadius: AppRadius.md, material: .ultraThinMaterial, stroke: .tinted(colors), elevation: .flat)
    }
}
