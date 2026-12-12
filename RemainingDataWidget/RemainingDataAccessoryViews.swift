import SwiftUI

extension RemainingDataPresentation {
    @ViewBuilder var circular: some View {
        if showsSuccess {
            Image(systemName: "checkmark.circle.fill").font(.title2)
                .symbolRenderingMode(.palette).foregroundStyle(.white, .green)
        } else if isRefreshing {
            ZStack {
                Circle().strokeBorder(.primary.opacity(0.2), lineWidth: 4)
                Text("更新中").font(.caption2.weight(.semibold))
            }
        } else if let service {
            Gauge(value: service.remainingGB, in: 0...service.totalCapacityGB) {
                Text("GB")
            } currentValueLabel: {
                gigabytes(service.remainingGB, size: 14, weight: .semibold, compact: true)
            }
            .gaugeStyle(.accessoryCircular)
        } else {
            Text("-").font(.caption)
        }
    }

    var inline: Text {
        if showsSuccess { return Text("更新完了") }
        if isRefreshing { return Text("更新中") }
        guard let service else { return Text("データ未取得") }
        let remaining = gigabytes(service.remainingGB, size: 12, weight: .semibold)
        let capacity = gigabytes(service.totalCapacityGB, size: 12, weight: .semibold)
        let unit = Font.system(size: 12 * 0.85, weight: .semibold, design: .rounded)
        return Text("残\(remaining)\(Text("GB / ").font(unit))\(capacity)\(Text("GB").font(unit))")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
    }

    var rectangular: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let service {
                Text(title).font(.caption.weight(.semibold))
                linearMeter(ratio: service.remainingRatio).frame(height: 8)
                Text(String(format: "残量 %.2fGB / %.2fGB", service.remainingGB, service.totalCapacityGB))
            } else {
                Text("IIJmioデータ未取得")
            }
        }
        .font(.footnote)
    }
}
