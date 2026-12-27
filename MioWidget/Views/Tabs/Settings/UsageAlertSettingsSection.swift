import SwiftUI
import UserNotifications

struct UsageAlertSettingsSection: View {
    enum Period { case monthly, daily }

    @Binding var settings: UsageAlertSettings
    @FocusState.Binding var focusedField: Period?
    @State private var status: UNAuthorizationStatus?
    @State private var request = Request.idle
    @State private var showsHelp = false
    @State private var dailyDraft: Int?
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    private enum Request { case idle, requesting, failed }

    var body: some View {
        Section {
            Toggle(isOn: $settings.isEnabled) {
                SettingsLabel(title: "使いすぎアラート", systemImage: "bell.fill", tint: .orange)
            }
            if settings.isEnabled {
                threshold(.monthly, value: $settings.monthlyThresholdMB)
                threshold(.daily, value: $dailyDraft)
                Toggle(isOn: $settings.isHighSpeedAutoOffEnabled) {
                    SettingsLabel(title: "高速通信の自動オフ", subtitle: "高速通信量に「日ごとの基準」を適用",
                                  systemImage: "bolt.slash.fill", tint: .indigo)
                }
                .disabled((dailyDraft ?? 0) <= 0 && !settings.isHighSpeedAutoOffEnabled)
                permissionRows
            }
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
                Text("使いすぎアラートでは、高速と低速の通信量の合計が基準を超えると、グラフと一覧で強調表示します。自動オフは「日ごとの基準」を使い、高速通信量だけで判定します。通知を許可すると、アプリ・ウィジェット・ショートカットでの更新時に基準の超過や自動オフをお知らせします。データがない日は通知しません。")
            }
        } footer: {
            if settings.isEnabled {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("基準を超えると、次の更新時に回線ごとに月1回・日1回まで通知します。")
                    if settings.dailyHighSpeedLimitMB != nil {
                        Text("自動でオフにした回線だけ、翌日（日本時間）以降の更新でオンに戻します。自動オフを解除した場合は手動でオンにしてください。")
                    }
                    Text("自動更新の時刻は iOS が決めます。")
                }
            }
        }
        .onChange(of: settings.isEnabled) { _, enabled in
            if enabled {
                requestPermission()
            } else {
                focusedField = nil
                settings.isHighSpeedAutoOffEnabled = false
            }
        }
        .onChange(of: settings.dailyThresholdMB, initial: true) { _, value in dailyDraft = value }
        .onChange(of: settings.isHighSpeedAutoOffEnabled) { _, _ in focusedField = nil }
        .onChange(of: focusedField) { previous, _ in
            if previous == .daily { commitDailyThreshold() }
        }
        .onDisappear { commitDailyThreshold() }
        .task(id: scenePhase) { if scenePhase == .active { await refreshStatus() } }
    }

    // 入力途中の「1」「15」などをウィジェットが上限として使わないようにする。
    private func commitDailyThreshold() {
        guard dailyDraft != settings.dailyThresholdMB else { return }
        settings.dailyThresholdMB = dailyDraft
        if (dailyDraft ?? 0) <= 0 { settings.isHighSpeedAutoOffEnabled = false }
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
