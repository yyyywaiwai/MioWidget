import SwiftUI

struct ServiceUsageRing: View {
    let ratio: Double
    let colors: [Color]
    let compact: Bool
    @ScaledMetric(relativeTo: .title2) private var diameter: CGFloat = 70
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = min(diameter, compact ? 58 : 156)
        let width = size * 0.105
        let percent = ratio.formatted(.percent.precision(.fractionLength(0)))
        ZStack {
            Circle().strokeBorder(.quaternary, lineWidth: width)
            if ratio > 0 {
                Circle().inset(by: width / 2).trim(from: 0, to: min(ratio, 1))
                    .stroke(AngularGradient(colors: colors, center: .center,
                                            startAngle: .zero, endAngle: .degrees(min(ratio, 1) * 360)),
                            style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .snappy, value: ratio)
            }
            VStack(spacing: 0) {
                Text("残り").font(.caption).foregroundStyle(.secondary)
                Text(percent)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit().contentTransition(.numericText(value: ratio))
            }
            .lineLimit(1).minimumScaleFactor(0.55)
            .frame(width: size * 0.68, height: size * 0.62)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("残量の割合")
        .accessibilityValue(Text(percent))
    }
}
