import SwiftUI
import UserNotifications

struct UsageAlertSettingsSection: View {
    @Binding var settings: UsageAlertSettings
    @State private var status: UNAuthorizationStatus?
    @State private var request = Request.idle
    @State private var showsHelp = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focusedField: Period?
    private enum Period { case monthly, daily }
    private enum Request { case idle, requesting, failed }

    var body: some View {
        Section {
            Toggle(isOn: $settings.isEnabled) {
                SettingsLabel(title: "使いすぎアラート", systemImage: "bell.fill", tint: .orange)
            }
            if settings.isEnabled {
                threshold(.monthly, value: $settings.monthlyThresholdMB)
                threshold(.daily, value: $settings.dailyThresholdMB)
                permissionRows
            }
        } header: {
            Button { showsHelp = true } label: {
                HStack(spacing: AppSpacing.sm) {
                    Text("通知")
                    Image(systemName: "info.circle")
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("使いすぎアラートについて")
            .alert("使いすぎアラート", isPresented: $showsHelp) {
                Button("閉じる", role: .cancel) {}
            } message: {
                Text("高速と低速の通信量の合計が設定値を超えると、グラフと一覧で強調表示します。通知を許可すると、アプリ・ウィジェット・ショートカットでの更新時に超過をお知らせします。データがない日は通知しません。")
            }
        } footer: {
            if settings.isEnabled {
                Text("設定値を超えると、次の更新時に回線ごとに月1回・日1回まで通知します。自動更新の時刻は iOS が決めます。")
            }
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
        let title = period == .monthly ? "月ごとの基準" : "日ごとの基準"
        return LabeledContent(title) {
            HStack(spacing: AppSpacing.sm) {
                TextField("未設定", value: value, format: .number)
                    .keyboardType(.numberPad).focused($focusedField, equals: period)
                    .multilineTextAlignment(.trailing).monospacedDigit()
                    .foregroundStyle(.primary)
                    .accessibilityLabel("\(title)（メガバイト）")
                Text("MB").font(.subheadline).foregroundStyle(.secondary).accessibilityHidden(true)
            }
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
