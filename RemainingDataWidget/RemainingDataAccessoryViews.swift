import SwiftUI

extension RemainingDataPresentation {
    @ViewBuilder var circular: some View {
        if showsSuccess || isRefreshing {
            Image(systemName: showsSuccess ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath")
                .font(.title2).accessibilityLabel(showsSuccess ? "更新完了" : "更新中")
        } else if let item = series.first {
            if content == .balance, let service = item.service {
                if let ratio = service.remainingRatio, let remaining = service.remainingGB {
                    Gauge(value: ratio) {
                        Text("GB")
                    } currentValueLabel: {
                        Text(String(format: "%.1f", remaining))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                    }
                    .gaugeStyle(.accessoryCircular)
                    .accessibilityLabel("\(lineName(service))のデータ残量")
                } else {
                    VStack(spacing: 1) {
                        Text("残量").font(.caption2)
                        Text(shortBalance(service)).font(.caption.bold())
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                }
            } else {
                VStack(spacing: 1) {
                    Text(content == .billing ? "請求額" : period(item)).font(.caption2)
                    Text(amount(item.samples.last?.value)).font(.caption.bold())
                }
                .lineLimit(1).minimumScaleFactor(0.6)
            }
        } else {
            Text("—")
        }
    }

    private func shortBalance(_ service: WidgetServiceSnapshot) -> String {
        service.remainingGB.map { String(format: "%.1fGB", $0) } ?? "—"
    }

    var inline: Text {
        if showsSuccess { return Text("更新完了") }
        if isRefreshing { return Text("更新中") }
        guard let item = series.first else { return Text("データ未取得") }
        let usage = amount(item.samples.last?.value)
        if content == .balance, let service = item.service {
            return Text("残\(shortBalance(service))・今日\(usage)")
        }
        return Text("\(period(item)) \(usage)")
    }

    @ViewBuilder var rectangular: some View {
        if let item = series.first {
            VStack(alignment: .leading, spacing: 2) {
                if let service = item.service {
                    Text(lineName(service)).font(.caption2.weight(.medium))
                }
                if content == .balance, let service = item.service {
                    let remaining = service.remainingGB.map { String(format: "%.2f GB", $0) } ?? "—"
                    Text("残り \(remaining)").font(.headline)
                    if let ratio = service.remainingRatio {
                        ProgressView(value: ratio).progressViewStyle(.linear)
                    }
                    Text("今日 \(amount(item.samples.last?.value))").font(.caption)
                } else {
                    Text("\(period(item)) \(amount(item.samples.last?.value))").font(.subheadline.bold())
                    bars(item, labels: false).frame(height: 22)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.75).monospacedDigit()
        } else {
            Text("IIJmio データ未取得")
        }
    }
}
