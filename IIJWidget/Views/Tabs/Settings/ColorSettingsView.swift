import SwiftUI

struct ColorSettingsView: View {
    @Binding var colors: AccentColorSettings

    var body: some View {
        Form {
            Section("グラフ") {
                palette("月別の利用量", selection: $colors.monthlyChart)
                palette("日別の利用量", selection: $colors.dailyChart)
                palette("請求額", selection: $colors.billingChart)
            }
            Section {
                palette("通常", selection: $colors.widgetRingNormal)
                palette("残量 50% 以下", selection: $colors.widgetRingWarning50)
                palette("残量 20% 以下", selection: $colors.widgetRingWarning20)
            } header: {
                Text("残量リング")
            } footer: {
                Text("ホームとウィジェットに反映されます。ウィジェットで個別に指定した色が優先されます。")
            }
            Section("警告") {
                palette("使いすぎアラート", selection: $colors.usageAlertWarning)
            }
        }
        .scrollContentBackground(.hidden)
        .background(DashboardBackground())
        .navigationTitle("カラー設定")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func palette(_ title: String, selection: Binding<AccentPalette>) -> some View {
        Picker(title, selection: selection) {
            ForEach(AccentPalette.allCases) { color in
                HStack(spacing: AppSpacing.sm) {
                    Capsule().fill(LinearGradient(diagonal: color.chartGradient))
                        .frame(width: 34, height: 18)
                        .accessibilityHidden(true)
                    Text(color.displayName)
                }
                .tag(color)
            }
        }
        .pickerStyle(.navigationLink)
        .padding(.vertical, AppSpacing.xs)
    }
}
