import SwiftUI
import UserNotifications

struct UsageAlertSettingsSection: View {
    @Binding var settings: UsageAlertSettings
    @State private var status: UNAuthorizationStatus?
    @State private var request = Request.idle
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focusedField: Period?
    private enum Period { case monthly, daily }
    private enum Request { case idle, requesting, failed }

    var body: some View {
        Section {
            Toggle("使いすぎアラートを有効にする", isOn: $settings.isEnabled).tint(.accentColor)
            if settings.isEnabled {
                threshold(.monthly, value: $settings.monthlyThresholdMB)
                threshold(.daily, value: $settings.dailyThresholdMB)
                permissionRows
                Text("更新で超過を確認した時に通知します。回線ごとに日次・月次それぞれ1回。自動更新の時刻はiOSが決めます。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("使いすぎアラート").modifier(SettingsHint(topic: "使いすぎアラート", message:
                "設定したMBを超えるとグラフと一覧を強調表示します。通知を許可すると、アプリ・ウィジェット・ショートカットで更新した際に、当日・当月の超過を回線ごとに1回通知します。取得できた高速・低速の合計で判定し、欠測日は通知しません。"))
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if focusedField != nil {
                    Spacer()
                    Button("完了") { focusedField = nil }
                }
            }
        }
        .onChange(of: settings.isEnabled) { _, enabled in
            if enabled { requestPermission() } else { focusedField = nil }
        }
        .task(id: scenePhase) { if scenePhase == .active { await refreshStatus() } }
    }

    private func threshold(_ period: Period, value: Binding<Int?>) -> some View {
        HStack {
            Text(period == .monthly ? "今月に" : "当日に")
            TextField(period == .monthly ? "1000" : "100", value: value, format: .number)
                .keyboardType(.numberPad).focused($focusedField, equals: period)
                .multilineTextAlignment(.trailing).frame(minWidth: 72)
            Text("MBを超えた時警告")
        }
    }

    @ViewBuilder private var permissionRows: some View {
        switch status {
        case .authorized: Label("通知は許可されています", systemImage: "bell.badge")
        case .provisional: Label("通知センターに静かに通知します", systemImage: "bell")
        case .denied:
            Button("設定で通知を許可する") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Text("通知が許可されていないため、グラフと一覧の警告表示のみ有効です。")
                .font(.footnote).foregroundStyle(.secondary)
        case .notDetermined:
            Button("通知を許可する", action: requestPermission).disabled(request == .requesting)
        default: Text("通知設定を確認中…").foregroundStyle(.secondary)
        }
        if request == .failed {
            Text("通知の許可を確認できませんでした。再度お試しください。").font(.footnote).foregroundStyle(.red)
        }
    }

    private func refreshStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func requestPermission() {
        guard request != .requesting else { return }
        request = .requesting
        Task {
            var result = Request.idle
            defer { request = result }
            await refreshStatus()
            guard status == .notDetermined else { return }
            do { _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
            catch { result = .failed }
            await refreshStatus()
        }
    }
}
