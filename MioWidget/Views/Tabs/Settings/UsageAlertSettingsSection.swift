import SwiftUI
import UserNotifications

struct UsageAlertSettingsSection: View {
    enum Period { case monthly, daily }

    @Binding var settings: UsageAlertSettings
    @FocusState.Binding var focusedField: Period?
    @State private var status: UNAuthorizationStatus?
    @State private var request = Request.idle
    @State private var showsHelp = false
    @State private var showsLimitEditor = false
    @State private var limitDraft = ""
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    private enum Request { case idle, requesting, failed }

    private var usesNotifications: Bool { settings.isEnabled || settings.dailyHighSpeedLimitMB != nil }

    var body: some View {
        Section {
            Toggle(isOn: $settings.isEnabled) {
                SettingsLabel(title: "使いすぎアラート", systemImage: "bell.fill", tint: .orange)
            }
            if settings.isEnabled {
                threshold(.monthly, value: $settings.monthlyThresholdMB)
                threshold(.daily, value: $settings.dailyThresholdMB)
            }
            highSpeedLimit
            if usesNotifications { permissionRows }
        } header: {
            Button { showsHelp = true } label: {
                HStack(spacing: AppSpacing.sm) {
                    Text("通知と高速通信")
                    Image(systemName: "info.circle")
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("通知と高速通信について")
            .alert("通知と高速通信", isPresented: $showsHelp) {
                Button("閉じる", role: .cancel) {}
            } message: {
                Text("使いすぎアラートでは、高速と低速の通信量の合計が基準を超えると、グラフと一覧で強調表示します。自動オフの対象は高速通信量だけです。通知を許可すると、アプリ・ウィジェット・ショートカットでの更新時に基準の超過や自動オフをお知らせします。データがない日は通知しません。")
            }
        } footer: {
            if usesNotifications {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    if settings.isEnabled {
                        Text("基準を超えると、次の更新時に回線ごとに月1回・日1回まで通知します。")
                    }
                    if settings.dailyHighSpeedLimitMB != nil {
                        Text("1日の上限に達した回線は、データ更新時に高速通信をオフにします。自動でオフにした回線だけ、翌日（日本時間）以降の更新でオンに戻します。")
                    }
                    Text("自動更新の時刻は iOS が決めます。")
                }
            }
        }
        .onChange(of: settings.isEnabled) { _, enabled in if !enabled { focusedField = nil } }
        .onChange(of: usesNotifications) { _, enabled in if enabled { requestPermission() } }
        .task(id: scenePhase) { if scenePhase == .active { await refreshStatus() } }
    }

    private var highSpeedLimit: some View {
        Button {
            focusedField = nil
            limitDraft = settings.dailyHighSpeedLimitMB.map(String.init) ?? ""
            showsLimitEditor = true
        } label: {
            LabeledContent {
                Text(settings.dailyHighSpeedLimitMB.map { "\($0.formatted()) MB" } ?? "未設定")
                    .monospacedDigit().foregroundStyle(.tint)
            } label: {
                SettingsLabel(title: "高速通信の自動オフ", subtitle: "1日の上限（回線ごと）",
                              systemImage: "bolt.slash.fill", tint: .indigo)
            }
        }
        .alert("高速通信の自動オフ", isPresented: $showsLimitEditor) {
            TextField("例：150", text: $limitDraft)
                .keyboardType(.numberPad)
                .accessibilityLabel("1日の上限（メガバイト）")
            Button("設定") {
                if let limit = Int(limitDraft), limit > 0 { settings.dailyHighSpeedLimitMB = limit }
            }
            .disabled((Int(limitDraft) ?? 0) <= 0)
            if settings.dailyHighSpeedLimitMB != nil {
                Button("設定を解除", role: .destructive) { settings.dailyHighSpeedLimitMB = nil }
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("全回線に共通の上限をMB単位で入力してください。1日の高速通信量が上限に達した回線は更新時にオフになり、翌日（日本時間）以降の更新でオンに戻ります。設定を解除した場合は手動でオンにしてください。")
        }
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
            Text(settings.dailyHighSpeedLimitMB == nil
                 ? "通知が許可されていないため、グラフと一覧の警告表示のみ有効です。"
                 : "通知を許可しなくても、高速通信は自動で切り替わります。")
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
