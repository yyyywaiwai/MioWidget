import SwiftUI

struct SettingsTab: View {
    @Bindable var viewModel: AppViewModel
    @Binding var hasCompletedOnboarding: Bool
    let presentOnboarding: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var paletteInfoWidth: CGFloat = 150
    @State private var picker: PalettePicker?

    private struct PalettePicker: Identifiable {
        let title: String
        let selection: Binding<AccentPalette>
        var id: String { title }
    }

    var body: some View {
        Form {
            UsageAlertSettingsSection(settings: $viewModel.usageAlertSettings)
            displaySettings
            Section("プロジェクト") {
                if let url = URL(string: "https://github.com/yyyywaiwai/IIJWidget") {
                    Link(destination: url) { Label("GitHub リポジトリを開く", systemImage: "arrow.up.right.square") }
                        .modifier(SettingsHint(topic: "GitHub リポジトリ", message:
                            "このアプリはオープンソースです。MITライセンスの規約に従って自由にコードを利用できます"))
                }
            }
            Section {
                NavigationLink { DebugToolsView() } label: {
                    Label("キャッシュ・レスポンス確認", systemImage: "ladybug").foregroundStyle(Color.accentColor)
                        .modifier(SettingsHint(topic: "キャッシュ・レスポンス確認", message: "直近のAPIレスポンスをキャッシュから確認できます。"))
                }
                NavigationLink { RefreshLogView() } label: {
                    Label("リフレッシュログを確認", systemImage: "doc.text.magnifyingglass").foregroundStyle(Color.accentColor)
                        .modifier(SettingsHint(topic: "リフレッシュログ", message: "更新の実行履歴と結果を確認できます。"))
                }
            } header: { Text("デバッグ") } footer: {
                Text("作者から調査依頼があった時のみ使用してください。").font(.footnote)
            }
            SettingsLogoutSection {
                try viewModel.logout()
                hasCompletedOnboarding = false
                presentOnboarding()
            }
        }
        .scrollContentBackground(.hidden).background(Color(.systemGroupedBackground))
        .sheet(item: $picker) { row in
            NavigationStack {
                Picker("", selection: row.selection) {
                    ForEach(AccentPalette.allCases) { color in
                        HStack(spacing: 10) {
                            swatch(color)
                            Text(color.displayName)
                        }
                        .tag(color)
                    }
                }
                .pickerStyle(.wheel).padding(.horizontal).navigationTitle(row.title)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { picker = nil } } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var displaySettings: some View {
        Section("表示") {
            palette("月別グラフカラー", $viewModel.accentColors.monthlyChart)
            palette("日別グラフカラー", $viewModel.accentColors.dailyChart)
            palette("請求額グラフカラー", $viewModel.accentColors.billingChart)
            palette("ウィジェット円カラー (通常)", $viewModel.accentColors.widgetRingNormal)
            palette("ウィジェット円カラー (50%以下警告)", $viewModel.accentColors.widgetRingWarning50)
            palette("ウィジェット円カラー (20%以下警告)", $viewModel.accentColors.widgetRingWarning20)
            palette("使いすぎアラート警告カラー", $viewModel.accentColors.usageAlertWarning)
            Toggle("低速通信の通信量を表示", isOn: $viewModel.displayPreferences.showsLowSpeedUsage)
            Toggle("請求タブのグラフを表示", isOn: $viewModel.displayPreferences.showsBillingChart)
            Toggle("スクショ時に電話番号を隠す", isOn: $viewModel.displayPreferences.hidePhoneOnScreenshot)
        }
        .toggleStyle(.switch).tint(.accentColor)
    }

    private func palette(_ title: String, _ selection: Binding<AccentPalette>) -> some View {
        let color = selection.wrappedValue
        return Button { picker = PalettePicker(title: title, selection: selection) } label: {
            HStack {
                Text(title)
                Spacer(minLength: 12)
                HStack(spacing: 8) {
                    swatch(color).frame(width: 48)
                    Text(color.displayName).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
                }
                .frame(width: paletteInfoWidth, alignment: .leading)
            }
        }
    }

    private func swatch(_ palette: AccentPalette) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return shape.fill(LinearGradient(colors: palette.chartGradient, startPoint: .leading, endPoint: .trailing))
            .frame(width: 32, height: 16).overlay(shape.stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }
}

struct SettingsHint: ViewModifier {
    let topic, message: String
    @State private var isPresented = false

    func body(content: Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            content
            Button { isPresented = true } label: {
                Image(systemName: "info.circle").font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless).accessibilityLabel(topic + "のヒント").accessibilityHint("ヒントを表示")
            .popover(isPresented: $isPresented) {
                Text(message).font(.footnote).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                    .padding(12).frame(maxWidth: 260, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .presentationCompactAdaptation(.popover)
            }
            Spacer(minLength: 0)
        }
    }
}
