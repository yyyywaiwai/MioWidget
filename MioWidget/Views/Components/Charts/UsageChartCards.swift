import Charts
import SwiftUI

extension UsageChartDefault {
    var label: String { self == .monthly ? "月別" : "日別" }
    var systemImage: String { self == .monthly ? "calendar" : "clock" }
}

struct UsageChartCard<Service: Equatable>: View {
    let period: UsageChartDefault
    let services: [Service]
    let points: ([Service]) -> [UsageChartPoint]
    let accentColors: AccentColorSettings
    let warningIDs: Set<String>
    let compact: Bool
    let showsHeading: Bool
    @State private var state = UsageChartState()
    @State private var animateBars = false

    private var monthly: Bool { period == .monthly }
    private var unit: String { monthly ? "GB" : "MB" }

    var body: some View {
        let count = state.points.count
        let title = services.count > 1 ? "\(period.label)利用量（合計）" : "\(period.label)データ利用量"
        let subtitle = count == 0 ? "" : "直近\(count)\(monthly ? "か月" : "日")"
        VStack {
            if let point = state.selectedPoint ?? state.points.last {
                chart(selected: point)
                    .frame(minHeight: compact ? 100 : 114, idealHeight: 220, maxHeight: 320)
                    .onGeometryChange(for: Bool.self, of: { $0.size.width > 450 }) { wide in
                        let count = wide ? (monthly ? 12 : 14) : 7
                        if count != state.displayCount { state.rebuild(points: points(services), displayCount: count) }
                    }
            } else {
                ChartPlaceholder(text: "まだデータがありません")
            }
        }
        .modifier(DashboardCard(title: title, subtitle: subtitle, compact: compact, showsHeading: showsHeading))
        .onChange(of: services, initial: true) { state.rebuild(points: points(services), displayCount: state.displayCount) }
        .animateChartBars($animateBars, token: state.animationToken)
    }

    private func amount(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(monthly ? 2 : 0)))
        return "\(number) \(unit)"
    }

    private func chart(selected point: UsageChartPoint) -> some View {
        Chart {
            ForEach(state.indexedPoints, id: \.id) { entry in
                let warning = warningIDs.contains(entry.id)
                let palette = warning ? accentColors.usageAlertWarning : accentColors[period]
                let selected = state.selectedIndex ?? state.points.indices.last
                BarMark(x: .value(monthly ? "月" : "日", Double(entry.index)),
                        y: .value("合計(\(unit))", animateBars ? entry.value : 0),
                        width: .fixed(state.barWidth), stacking: .unstacked)
                    .foregroundStyle(LinearGradient(colors: palette.secondaryChartGradient,
                                                    startPoint: .bottom, endPoint: .top))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .opacity(selected == entry.index || warning ? 1 : 0.62)
                    .accessibilityLabel(entry.id)
                    .accessibilityValue(amount(entry.value) + (warning ? "、使いすぎアラート" : ""))
            }
        }
        .modifier(BarChartAxes(labels: state.points.map(\.displayLabel), yMax: state.yMaxValue,
                               selection: $state.selectedX, selectedValue: point.value,
                               callout: ChartCallout(title: point.displayLabel, valueText: amount(point.value))))
    }
}

struct BarChartAxes: ViewModifier {
    let labels: [String]
    let yMax: Double
    @Binding var selection: Double?
    let selectedValue: Double
    let callout: ChartCallout
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var calloutSize = CGSize.zero
    @ScaledMetric(relativeTo: .caption) private var labelHeight: CGFloat = 16

    func body(content: Content) -> some View {
        content.chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: verticalSizeClass == .compact ? 2 : 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
                AxisValueLabel()
            }
        }
        .chartXAxis(.hidden)
        .chartYScale(domain: 0...yMax)
        .chartXScale(domain: discreteDomain(forCount: labels.count))
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let frame = proxy.plotFrame, !geometry[frame].isEmpty {
                    let plot = geometry[frame]
                    // 軸ラベルも棒・選択線と同じプロット座標で中央に揃える。
                    ForEach(labels.indices, id: \.self) { index in
                        if let x = proxy.position(forX: Double(index)) {
                            Text(labels[index])
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1).minimumScaleFactor(0.65)
                                .frame(width: max(1, plot.width / CGFloat(labels.count) - 2), height: labelHeight)
                                .position(x: plot.minX + x, y: plot.maxY + AppSpacing.xs + labelHeight / 2)
                                .accessibilityHidden(true)
                        }
                    }
                    let selected = selection ?? Double(labels.count - 1)
                    if let x = proxy.position(forX: selected), let y = proxy.position(forY: selectedValue) {
                        let center = plot.minX + x
                        let halfWidth = calloutSize.width / 2
                        let clamped = min(max(center, plot.minX + halfWidth), plot.maxX - halfWidth)
                        Path { path in
                            path.move(to: CGPoint(x: center, y: plot.minY - AppSpacing.xs))
                            path.addLine(to: CGPoint(x: center, y: plot.minY + y))
                        }
                        .stroke(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .allowsHitTesting(false)
                        callout
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGSize.self, of: { $0.size }) { calloutSize = $0 }
                            .position(x: clamped, y: plot.minY - AppSpacing.xs - calloutSize.height / 2)
                    }
                    Color.clear.contentShape(Rectangle())
                        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { drag in
                            guard plot.contains(drag.location),
                                  let x = proxy.value(atX: drag.location.x - plot.minX, as: Double.self) else { return }
                            selection = x.rounded()
                        })
                }
            }
        }
        .padding(.top, calloutSize.height + AppSpacing.xs)
        .padding(.bottom, labelHeight + AppSpacing.xs)
    }
}

extension View {
    func animateChartBars(_ animate: Binding<Bool>, token: String) -> some View {
        modifier(ChartBarAnimation(animate: animate, token: token))
    }
}

private struct ChartBarAnimation: ViewModifier {
    @Binding var animate: Bool
    let token: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.onAppear { triggerBarAnimation() }
            .onChange(of: token) { triggerBarAnimation() }
            .onDisappear { animate = false }
    }

    private func triggerBarAnimation() {
        guard !reduceMotion else {
            animate = true
            return
        }
        animate = false
        Task { @MainActor in
            await Task.yield()
            withAnimation(.snappy(duration: 0.4)) { animate = true }
        }
    }
}
