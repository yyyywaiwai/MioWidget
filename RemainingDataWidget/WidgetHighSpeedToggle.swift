import AppIntents
import SwiftUI
import WidgetKit

// WidgetKit の描画では UIKit のスイッチに依存しない。タップと状態の先行表示は Toggle に任せる。
private struct WidgetSwitchStyle: ToggleStyle {
    let style: WidgetHighSpeedToggle.Style
    @Environment(\.widgetRenderingMode) private var renderingMode

    func makeBody(configuration: Configuration) -> some View {
        let (hitArea, inset) = style.switchMetrics
        let width = hitArea.width - 2 * inset
        let on = configuration.isOn
        let fullColor = renderingMode == .fullColor
        let track = fullColor ? (on ? Color.green : Color.gray.opacity(0.42))
                              : Color.primary.opacity(on ? 0.5 : 0.22)
        // WidgetKit の操作領域を保ったまま、描画だけを内側に寄せる。
        Capsule().inset(by: inset)
            .fill(track)
            .overlay(alignment: on ? .trailing : .leading) {
                Capsule()
                    .fill(fullColor ? Color.white : Color.primary)
                    .frame(width: width * 0.55)
                    .padding(inset + 2)
            }
            .frame(width: hitArea.width, height: hitArea.height)
            .contentShape(Rectangle())
    }
}

struct WidgetHighSpeedToggle: View {
    enum Style {
        case compact, withLine, circular, rectangular

        var switchMetrics: (hitArea: CGSize, inset: CGFloat) {
            switch self {
            case .compact, .withLine: (CGSize(width: 48, height: 28), 4)
            case .circular: (CGSize(width: 42, height: 23), 3)
            case .rectangular: (CGSize(width: 56, height: 32), 5)
            }
        }
    }

    private let service: WidgetServiceSnapshot?
    private let state: WidgetHighSpeedState
    private let style: Style
    private let shortLine: String
    @Environment(\.colorScheme) private var colorScheme

    init(snapshot: WidgetSnapshot?, date: Date, lineID: String?, style: Style = .withLine) {
        self.style = style
        service = snapshot?.highSpeedService(id: lineID)
        shortLine = service.flatMap { snapshot?.shortLineName(for: $0) } ?? ""
        if let snapshot, let service {
            state = snapshot.highSpeedState(for: service.id, at: date)
        } else if snapshot?.services.isEmpty != false {
            state = snapshot?.isRefreshing(at: date) == true ? .refreshing : .unknown
        } else {
            state = .unavailable
        }
    }

    var body: some View {
        Group {
            if case .current(let enabled) = state, let service {
                speedToggle(for: service, enabled: enabled)
            } else if state == .failed || state == .unknown {
                // ボタンのラベルに invalidatableContent を付けると再取得のタップがアプリ起動になる。
                Button(intent: RefreshWidgetIntent()) { statusLabel }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(lineName) \(state.description)")
                    .accessibilityHint("最新の状態を取得する")
            } else {
                statusLabel
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(lineName) \(state.description)")
                    .accessibilityHint(state.retryHint)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .privacySensitive()
    }

    @ViewBuilder private func speedToggle(for service: WidgetServiceSnapshot, enabled: Bool) -> some View {
        let control = Toggle(isOn: enabled, intent: SetWidgetHighSpeedIntent(lineID: service.id, enabled: !enabled)) {
            Text("\(lineName)の高速通信")
        }
        .toggleStyle(WidgetSwitchStyle(style: style))
        .accessibilityLabel("\(lineName)の高速通信")

        switch style {
        case .compact, .withLine:
            HStack(spacing: 3) {
                if style == .withLine {
                    lineTag
                } else {
                    Image(systemName: "bolt.fill").font(.caption2)
                        .foregroundStyle(.secondary).accessibilityHidden(true)
                }
                control
            }
        case .circular:
            VStack(spacing: 1) {
                Text(shortLine).font(.caption2.monospacedDigit()).accessibilityHidden(true)
                control
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { AccessoryWidgetBackground() }
        case .rectangular:
            HStack(spacing: 5) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(lineName).font(.caption.monospacedDigit())
                    Text("高速通信").font(.subheadline.bold())
                }
                .accessibilityHidden(true)
                Spacer(minLength: 0)
                control
            }
        }
    }

    private var lineName: String {
        guard let service else { return "" }
        return "回線\(service.number)" + (service.phoneSuffix.map { " · \($0)" } ?? "")
    }

    private var lineTag: some View {
        VStack(spacing: 0) {
            Text(shortLine).monospacedDigit()
            Text("高速").foregroundStyle(.secondary)
        }
        .font(.system(size: 10, weight: .semibold))
        .fixedSize()
        .accessibilityHidden(true)
    }

    // 白い背景でも小さな文字を読めるよう、ライト表示では濃色を使う。
    private var statusColor: Color {
        switch state {
        case .failed:
            colorScheme == .dark ? Color(red: 1, green: 0.48, blue: 0.44) : Color(red: 0.70, green: 0.14, blue: 0.10)
        case .rateLimited:
            colorScheme == .dark ? .orange : Color(red: 0.64, green: 0.27, blue: 0.02)
        default:
            .primary
        }
    }

    @ViewBuilder private var statusLabel: some View {
        switch style {
        case .compact, .withLine:
            HStack(spacing: 3) {
                if style == .withLine, service != nil { lineTag }
                VStack(spacing: 1) {
                    HStack(spacing: 3) {
                        if !state.hasSwitchError { Image(systemName: state.symbol) }
                        Text(state.title)
                    }
                    recovery
                }
                .font(.system(size: state.hasSwitchError ? 10 : 11, weight: .bold))
                .foregroundStyle(statusColor)
                .padding(.horizontal, 5)
                .frame(minWidth: 50, minHeight: 30)
                .background(statusColor.opacity(0.11), in: Capsule())
            }
            .contentShape(Rectangle())
        case .circular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    if service == nil {
                        Image(systemName: state.symbol)
                    } else {
                        Text(shortLine).font(.caption2.monospacedDigit())
                    }
                    Text(state.title).font(state.hasSwitchError ? .system(size: 10, weight: .bold) : .caption.bold())
                    recovery
                }
                .padding(3)
            }
            .contentShape(Circle())
        case .rectangular:
            HStack(spacing: 7) {
                Image(systemName: state.symbol).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    if service != nil { Text(lineName).font(.caption.monospacedDigit()) }
                    Text(state.description).font(.subheadline.bold())
                    recovery
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
    }

    @ViewBuilder private var recovery: some View {
        let wide = style == .rectangular
        Group {
            if case .rateLimited(let deadline) = state {
                HStack(spacing: 2) {
                    if wide { Text("再試行まで") } else { Image(systemName: "hourglass") }
                    let start = deadline.addingTimeInterval(-WidgetSnapshot.highSpeedRetryInterval)
                    Text(timerInterval: start...deadline, countsDown: true, showsHours: false)
                        .monospacedDigit()
                        .frame(width: wide ? 36 : 28)
                }
            } else if state == .failed || (state == .unknown && wide) {
                HStack(spacing: 2) {
                    Image(systemName: "arrow.clockwise")
                    Text(wide ? "タップで再取得" : "再取得")
                }
            }
        }
        .font(wide ? .caption2 : .system(size: 10, weight: .medium))
    }
}

private extension WidgetHighSpeedState {
    var retryHint: String {
        if case .rateLimited = self { HighSpeedError.tooFrequent.localizedDescription } else { "" }
    }

    var hasSwitchError: Bool {
        switch self {
        case .failed, .rateLimited: true
        default: false
        }
    }

    var symbol: String {
        switch self {
        case .current(let enabled): enabled ? "bolt.fill" : "tortoise.fill"
        case .refreshing, .rateLimited: "hourglass"
        case .failed: "exclamationmark.triangle.fill"
        case .unknown: "arrow.clockwise"
        case .unavailable: "simcard"
        }
    }

    var title: String {
        switch self {
        case .current(let enabled): enabled ? "高速" : "低速"
        case .refreshing: "更新中"
        case .failed: "切替エラー"
        case .rateLimited: "切替制限中"
        case .unknown: "未取得"
        case .unavailable: "要設定"
        }
    }

    var description: String {
        switch self {
        case .current(let enabled): enabled ? "高速通信 オン" : "高速通信 オフ"
        case .refreshing: "更新中"
        case .failed: "高速通信 切替エラー"
        case .rateLimited: "高速通信 切替制限中"
        case .unknown: "高速通信 未取得"
        case .unavailable: "回線を選択してください"
        }
    }
}
