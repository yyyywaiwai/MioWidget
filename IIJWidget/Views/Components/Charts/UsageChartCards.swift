import Charts
import SwiftUI

extension UsageChartDefault {
    var label: String { self == .monthly ? "月別" : "日別" }
    var systemImage: String { self == .monthly ? "calendar" : "clock" }

    func exceedsThreshold(_ value: Double, settings: UsageAlertSettings) -> Bool {
        let threshold = self == .monthly ? settings.monthlyThresholdMB : settings.dailyThresholdMB
        guard settings.isEnabled, let threshold else { return false }
        return (self == .monthly ? value * 1024 : value) > Double(threshold)
    }
}

struct UsageChartCard<Service: Equatable>: View {
    let period: UsageChartDefault
    let services: [Service]
    let points: ([Service]) -> [UsageChartPoint]
    let accentColors: AccentColorSettings
    let alerts: UsageAlertSettings
    @State private var state = UsageChartState()
    @State private var animateBars = false

    private var monthly: Bool { period == .monthly }
    private var unit: String { monthly ? "GB" : "MB" }

    var body: some View {
        let subtitle = "直近\(state.displayCount)\(monthly ? "か月" : "日") (\(unit))"
        DashboardCard(title: "\(period.label)データ利用量", subtitle: subtitle) {
            if state.points.isEmpty {
                ChartPlaceholder(text: "まだデータがありません")
            } else {
                chart.frame(height: 220)
                    .onGeometryChange(for: Bool.self, of: { $0.size.width > 450 }) { wide in
                        let count = wide ? (monthly ? 12 : 14) : 7
                        if count != state.displayCount { state.rebuild(points: points(services), displayCount: count) }
                    }
            }
        }
        .onChange(of: services, initial: true) { state.rebuild(points: points(services), displayCount: state.displayCount) }
        .animateChartBars($animateBars, token: state.animationToken)
    }

    private var chart: some View {
        Chart {
            ForEach(state.indexedPoints, id: \.id) { entry in
                let warning = period.exceedsThreshold(entry.value, settings: alerts)
                let palette = warning ? accentColors.usageAlertWarning : accentColors[period]
                BarMark(x: .value(monthly ? "月インデックス" : "日インデックス", Double(entry.index)),
                        y: .value("合計(\(unit))", animateBars ? entry.value : 0), width: .fixed(state.barWidth))
                    .foregroundStyle(LinearGradient(colors: palette.secondaryChartGradient,
                                                    startPoint: .bottom, endPoint: .top))
                    .clipShape(RoundedRectangle(cornerRadius: monthly ? 6 : 5, style: .continuous))
                    .opacity(state.selectedIndex == entry.index ? 1 : 0.85)
            }
            if let x = state.selectedX, let point = state.selectedPoint {
                RuleMark(x: .value("選択", x), yStart: .value("最小", 0), yEnd: .value("選択値", point.value))
                    .lineStyle(.init(lineWidth: 1.5, dash: [4, 3]))
                    .foregroundStyle(.secondary.opacity(0.6))
            }
        }
        .barChartAxes(labels: state.points.map(\.displayLabel), yMax: state.yMaxValue)
        .chartXSelection(value: $state.selectedX)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let frame = proxy.plotFrame, !geometry[frame].isNull {
                    overlay(proxy, rect: geometry[frame])
                }
            }
        }
        .padding(.bottom, 18)
    }

    private func overlay(_ proxy: ChartProxy, rect: CGRect) -> some View {
        ZStack(alignment: .topLeading) {
            if let selected = state.selectedX, let point = state.selectedPoint,
               let x = proxy.position(forX: selected) {
                let y = (proxy.position(forY: point.value) ?? 0) - 52 // 吹き出しの高さ 44 + 余白 8
                let text = String(format: monthly ? "%.1fGB" : "%.0fMB", point.value)
                ChartCallout(title: point.displayLabel, valueText: text)
                    .position(x: rect.minX + x, y: rect.minY + max(-12, y))
                    .allowsHitTesting(false)
            }
            Color.clear.contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    let x = drag.location.x - rect.minX
                    if (0...rect.width).contains(x), let value = proxy.value(atX: x, as: Double.self) {
                        state.selectedX = state.axisPositions.min { abs($0 - value) < abs($1 - value) }
                    }
                })
        }
    }
}

extension View {
    func barChartAxes(labels: [String], yMax: Double) -> some View {
        chartYAxis { AxisMarks(position: .leading) }
            .chartXAxis {
                AxisMarks(values: labels.indices.map(Double.init)) { value in
                    if let x = value.as(Double.self), let index = Int(exactly: x), labels.indices.contains(index) {
                        AxisGridLine(centered: true)
                        AxisTick(centered: true)
                        AxisValueLabel { Text(labels[index]).font(.caption2).foregroundStyle(.secondary) }
                    }
                }
            }
            .chartYScale(domain: 0...yMax)
            .chartXScale(domain: discreteDomain(forCount: labels.count))
    }

    func animateChartBars(_ animate: Binding<Bool>, token: String) -> some View {
        func triggerBarAnimation() {
            animate.wrappedValue = false
            Task { @MainActor in
                await Task.yield()
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85, blendDuration: 0.15)) {
                    animate.wrappedValue = true
                }
            }
        }
        return self.onAppear { triggerBarAnimation() }
            .onChange(of: token) { triggerBarAnimation() }
            .onDisappear { animate.wrappedValue = false }
    }
}
