import SwiftUI

struct ServiceUsageRing: View {
    let remainingGB, totalCapacityGB, ratio: Double
    let colors: [Color]
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let width = size * 0.12
        let percent = Int((ratio * 100).rounded())
        let amount = String(format: "%.2fギガバイト、全%.0fギガバイト中", remainingGB, totalCapacityGB)
        ZStack {
            Circle().stroke(Color.primary.opacity(scheme == .dark ? 0.12 : 0.06), lineWidth: width)
            if ratio > 0 {
                Circle().trim(from: 0, to: ratio)
                    .stroke(AngularGradient(colors: colors + [colors.first ?? .blue], center: .center),
                            style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85), value: ratio)
            }
            VStack(spacing: 2) {
                Text("\(remainingGB, specifier: "%.1f")")
                    .font(.system(size: size * 0.22, weight: .bold, design: .rounded))
                    .monospacedDigit().contentTransition(.numericText(value: remainingGB))
                Text("GB")
                    .font(.system(size: width, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("データ残量")
        .accessibilityValue("\(amount) 残り\(percent)パーセント")
    }
}
