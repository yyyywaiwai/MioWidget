import SwiftUI

extension RemainingDataPresentation {
    func circularMeter(_ service: WidgetServiceSnapshot, size: CGFloat) -> some View {
        let width = size * 0.11
        let gradient = AngularGradient(colors: colors + [colors.first ?? .blue], center: .center)
        return ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: width)
            Circle().trim(from: 0, to: max(0.03, service.remainingRatio))
                .stroke(gradient, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 1) {
                if isRefreshing {
                    ProgressView().scaleEffect(0.6)
                } else {
                    gigabytes(service.remainingGB, size: size * 0.22)
                    Text("GB").font(.system(size: width, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
    }

    func linearMeter(ratio: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15))
                Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(proxy.size.width * ratio, proxy.size.height))
            }
        }
        .compositingGroup().clipped()
    }
}
