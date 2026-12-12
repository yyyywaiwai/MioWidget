import Charts
import SwiftUI

struct BillingBarChart: View {
    let bill: BillSummaryResponse
    let palette: AccentPalette
    @State private var displayCount = 7
    @State private var animateBars = false

    var body: some View {
        let points = billingChartPoints(from: bill).suffix(displayCount)
        DashboardCard(title: "請求額の推移", subtitle: "直近\(displayCount)か月") {
            if points.isEmpty {
                ChartPlaceholder(text: "データが不足しています")
            } else {
                let labels = points.map(billingAxisLabel)
                let yMax = max(1, (points.map(\.value).max() ?? 0) * 1.08)
                let token = points.map { "\($0.id)-\($0.value)" }.joined(separator: "|")
                Chart(Array(points.enumerated()), id: \.element.id) { index, point in
                    let amount = point.value.formatted(.currency(code: "JPY").precision(.fractionLength(0)))
                    BarMark(x: .value("月インデックス", Double(index)),
                            y: .value("金額(¥)", animateBars ? point.value : 0), width: .fixed(20))
                        .foregroundStyle(gradient(unpaid: point.isUnpaid))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .accessibilityLabel(labels[index])
                        .accessibilityValue(point.isUnpaid ? "\(amount)、未払い" : amount)
                        .annotation(position: .top) {
                            HStack(spacing: 2) {
                                if point.isUnpaid {
                                    Image(systemName: "exclamationmark.circle.fill")
                                        .font(.system(size: 8)).foregroundStyle(.red)
                                }
                                Text(amount).font(.caption2).foregroundStyle(.secondary)
                            }
                            .accessibilityHidden(true)
                        }
                }
                .barChartAxes(labels: labels, yMax: yMax)
                .padding(.bottom, 18)
                .onGeometryChange(for: Int.self) { $0.size.width > 450 ? 12 : 7 } action: { displayCount = $0 }
                .frame(height: 260)
                .animateChartBars($animateBars, token: token)
            }
        }
    }

    private func gradient(unpaid: Bool) -> LinearGradient {
        let base = palette.secondaryChartGradient
        let warning = [base.first?.opacity(0.6) ?? .orange.opacity(0.7), Color.red.opacity(0.9)]
        return LinearGradient(colors: unpaid ? warning : base, startPoint: .bottom, endPoint: .top)
    }
}
