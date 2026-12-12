import SwiftUI

struct ChartCallout: View {
    let title, valueText: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let shadow = Color.black.opacity(dark ? 0.4 : 0.1)
        let border: [Color] = [.white.opacity(dark ? 0.2 : 0.7), .white.opacity(dark ? 0.05 : 0.25)]
        VStack(spacing: 6) {
            Text(title).font(.system(.caption2, design: .rounded, weight: .medium)).foregroundStyle(.secondary)
            Text(valueText).font(.system(.callout, design: .rounded, weight: .bold)).foregroundStyle(.primary)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            shape.fill(.ultraThinMaterial)
                .overlay { shape.stroke(LinearGradient(diagonal: border)) }
                .shadow(color: shadow, radius: 12, y: 6)
                .shadow(color: shadow.opacity(0.5), radius: 3, y: 2)
        }
    }
}
