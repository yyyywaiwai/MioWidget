import SwiftUI

struct SettingsTab: View {
    @Bindable var viewModel: AppViewModel
    @Binding var hasCompletedOnboarding: Bool
    let presentOnboarding: () -> Void
    @FocusState private var focusedThreshold: UsageAlertSettingsSection.Period?

    var body: some View {
        Form {
            displaySettings
            Section("プライバシー") {
                Toggle(isOn: $viewModel.displayPreferences.hidePhoneOnScreenshot) {
                    SettingsLabel(title: "電話番号を隠す", subtitle: "スクリーンショットの撮影時",
                                  systemImage: "lock.fill", tint: .teal)
                }
            }
            UsageAlertSettingsSection(settings: $viewModel.usageAlertSettings, focusedField: $focusedThreshold)
            connection
            project
            debugTools
            SettingsLogoutSection {
                try viewModel.logout()
                hasCompletedOnboarding = false
                presentOnboarding()
            }
        }
        .toggleStyle(.switch)
        .tint(.accentColor)
        .scrollContentBackground(.hidden)
        .background(DashboardBackground())
        // Section に付けると行ごとに「完了」が表示されるため、Form にまとめる。
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if focusedThreshold != nil {
                    Spacer()
                    Button("完了") { focusedThreshold = nil }
                }
            }
        }
    }

    private var displaySettings: some View {
        Section("表示") {
            Toggle(isOn: $viewModel.displayPreferences.showsLowSpeedUsage) {
                SettingsLabel(title: "低速通信量を表示", systemImage: "tortoise.fill", tint: .blue)
            }
            Toggle(isOn: $viewModel.displayPreferences.showsBillingChart) {
                SettingsLabel(title: "請求額のグラフを表示", systemImage: "chart.bar.fill", tint: .indigo)
            }
            Toggle(isOn: $viewModel.displayPreferences.showsWidgetHighSpeedToggle) {
                SettingsLabel(title: "高速通信スイッチを表示", subtitle: "ホーム画面のウィジェット",
                              systemImage: "bolt.fill", tint: .orange)
            }
            NavigationLink {
                ColorSettingsView(colors: $viewModel.accentColors)
            } label: {
                LabeledContent {
                    palettePreview
                } label: {
                    SettingsLabel(title: "カラー設定", systemImage: "paintpalette.fill", tint: .purple)
                }
            }
        }
    }

    private var palettePreview: some View {
        let colors = viewModel.accentColors
        let sample = [colors.monthlyChart, colors.dailyChart, colors.widgetRingNormal, colors.usageAlertWarning]
        return HStack(spacing: AppSpacing.xs) {
            ForEach(sample.indices, id: \.self) { index in
                Circle().fill(LinearGradient(diagonal: sample[index].chartGradient))
                    .frame(width: 18, height: 18)
            }
        }
        .accessibilityHidden(true)
    }

    private var connection: some View {
        Section {
            NavigationLink { GAPIAppVersionView(viewModel: viewModel) } label: {
                LabeledContent {
                    Text(viewModel.gapiAppVersion).monospacedDigit()
                } label: {
                    SettingsLabel(title: "アプリバージョン", subtitle: "GAPI に送る My IIJmio のバージョン",
                                  systemImage: "tag.fill", tint: .green)
                }
            }
        } header: {
            Text("接続")
        } footer: {
            Text("公式アプリの更新を求めるエラーが出たときに変更します。")
        }
    }

    @ViewBuilder private var project: some View {
        if let url = URL(string: "https://github.com/yyyywaiwai/MioWidget") {
            Section("プロジェクト") {
                Link(destination: url) {
                    HStack {
                        SettingsLabel(title: "GitHub リポジトリ", subtitle: "オープンソース・MIT ライセンス",
                                      systemImage: "chevron.left.forwardslash.chevron.right", tint: .gray)
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.footnote.bold())
                            .foregroundStyle(.tint).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private var debugTools: some View {
        Section {
            NavigationLink { DebugToolsView() } label: {
                SettingsLabel(title: "キャッシュとレスポンス", subtitle: "直近の API 応答を確認",
                              systemImage: "ladybug.fill", tint: .gray)
            }
            NavigationLink { RefreshLogView() } label: {
                SettingsLabel(title: "リフレッシュログ", subtitle: "更新の日時と結果を確認",
                              systemImage: "clock.arrow.circlepath", tint: .gray)
            }
        } header: {
            Text("デバッグ")
        } footer: {
            Text("開発者から調査を依頼されたときにのみお使いください。")
        }
    }
}
