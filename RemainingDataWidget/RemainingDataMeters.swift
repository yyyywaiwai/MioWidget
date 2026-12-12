import SwiftUI

extension RemainingDataPresentation {
    @ViewBuilder func ring(_ service: WidgetServiceSnapshot, size: CGFloat, showsAmount: Bool = false) -> some View {
        if let remaining = service.remainingGB, let ratio = service.remainingRatio {
            ring(remaining: remaining, ratio: ratio, size: size, showsAmount: showsAmount)
        }
    }

    private func ring(remaining: Double, ratio: Double, size: CGFloat, showsAmount: Bool) -> some View {
        let colors = entry.accentColors.widgetRingColors(for: ratio)
        let width = size * 0.105
        return ZStack {
            Circle().stroke(Color.primary.opacity(0.085), lineWidth: width)
            if ratio > 0 {
                Circle().trim(from: 0, to: ratio)
                    .stroke(AngularGradient(colors: colors + colors.prefix(1), center: .center),
                            style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
            }
            if showsAmount {
                VStack(spacing: 0) {
                    Text(String(format: "%.2f", remaining))
                        .font(.system(size: size * 0.24, weight: .bold, design: .rounded))
                    Text("GB").font(.system(size: size * 0.14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(ratio, format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: size * 0.235, weight: .bold, design: .rounded))
            }
        }
        .padding(width / 2)
        .frame(width: size, height: size)
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("残量")
        .accessibilityValue("\(remaining, specifier: "%.2f") GB、\(ratio, format: .percent.precision(.fractionLength(0)))")
    }

    func bars(_ item: WidgetSeries, labels: Bool = true, values: Bool = false) -> some View {
        let gradient = LinearGradient(colors: palette.chartGradient, startPoint: .bottom, endPoint: .top)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(item.samples) { point in
                let latest = point.id == item.samples.last?.id
                VStack(spacing: 3) {
                    GeometryReader { geometry in
                        let scale = chartMaximum > 0 ? (point.value ?? 0) / chartMaximum : 0
                        let height = max(2, (geometry.size.height - (values ? 16 : 0)) * scale)
                        VStack(spacing: 3) {
                            if values {
                                Text(amount(point.value)).font(.system(size: 10, weight: .medium, design: .rounded))
                            }
                            if point.value != nil {
                                RoundedRectangle(cornerRadius: min(5, height / 4))
                                    .fill(gradient)
                                    .opacity(latest ? 1 : 0.62)
                                    .frame(width: min(28, geometry.size.width * 0.78), height: height)
                                    .widgetAccentable()
                            } else {
                                Capsule().fill(.tertiary).frame(width: 6, height: 1)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                    if labels {
                        Text(small && content == .billing ? point.axisLabel.replacingOccurrences(of: "月", with: "") : point.axisLabel)
                            .font(.system(size: 10, weight: latest ? .bold : .medium, design: .rounded))
                            .foregroundStyle(latest ? .primary : .secondary)
                            .minimumScaleFactor(0.6)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(point.id)
                .accessibilityValue(point.value == nil ? "未取得" : amount(point.value))
            }
        }
    }
}
