import SwiftUI

/// サイズ別の表示で同じ時点の更新状態・警告色を使う。
@MainActor
struct RemainingDataPresentation {
    let entry: RemainingDataEntry
    private let now = Date()

    var service: WidgetServiceSnapshot? { entry.snapshot?.primaryService }
    var isRefreshing: Bool { entry.snapshot?.isRefreshing == true }
    var showsSuccess: Bool { entry.snapshot?.showsSuccess(at: now) == true }
    var colors: [Color] { entry.accentColors.widgetRingColors(for: service?.remainingRatio ?? 0.5) }

    var title: String {
        if showsSuccess { return "更新完了" }
        return isRefreshing ? "更新中..." : service?.serviceName ?? "IIJmio"
    }

    func gigabytes(_ value: Double, size: CGFloat, weight: Font.Weight = .bold, compact: Bool = false) -> Text {
        Text(String(format: compact ? "%.1f" : "%.2f", value))
            .font(.system(size: size, weight: weight, design: .rounded)).monospacedDigit()
    }
}
