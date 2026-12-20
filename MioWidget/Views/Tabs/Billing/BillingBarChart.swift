import Charts
import SwiftUI

struct BillingBarChart: View {
    let bill: BillSummaryResponse
    let palette: AccentPalette
    @State private var animateBars = false
    @State private var selectedX: Double?

    var body: some View {
        let points = Array(billingChartPoints(from: bill).suffix(12))
        let token = points.map { "\($0.id)-\($0.value)" }.joined(separator: "|")
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let last = points.indices.last {
                let selected = min(max(Int(selectedX?.rounded() ?? Double(last)), 0), last)
                let entry = points[selected].entry
                let amount = entry.isUnpaid == true ? "未払い " + entry.formattedAmount : entry.formattedAmount
                Chart(Array(points.enumerated()), id: \.element.id) { index, point in
                    BarMark(x: .value("月", Double(index)),
                            y: .value("金額(¥)", animateBars ? point.value : 0),
                            width: .fixed(points.count > 7 ? 13 : 20), stacking: .unstacked)
                        .foregroundStyle(gradient(unpaid: point.isUnpaid))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .opacity(index == selected || point.isUnpaid ? 1 : 0.52)
                        .accessibilityLabel(point.entry.formattedMonth)
                        .accessibilityValue(point.entry.formattedAmount + (point.isUnpaid ? "、未払い" : ""))
                }
                .modifier(BarChartAxes(labels: points.map(billingAxisLabel),
                                       yMax: max(1, (points.map(\.value).max() ?? 0) * 1.08),
                                       selection: $selectedX, selectedValue: points[selected].value,
                                       callout: ChartCallout(title: entry.formattedMonth, valueText: amount)))
                .frame(height: 220)
                .onChange(of: token) { selectedX = nil }
                .animateChartBars($animateBars, token: token)
            } else {
                ChartPlaceholder(text: "データが不足しています")
            }
        }
        .modifier(DashboardCard(title: "請求額の推移", subtitle: points.isEmpty ? "" : "直近\(points.count)か月"))
    }

    private func gradient(unpaid: Bool) -> LinearGradient {
        let colors = unpaid ? [Color.orange, .red] : palette.secondaryChartGradient
        return LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top)
    }
}
