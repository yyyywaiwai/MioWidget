import SwiftUI

struct SettingsLabel: View {
    let title: String
    var subtitle: String? = nil
    let systemImage: String
    let tint: Color
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 30

    var body: some View {
        let size = min(iconSize, 42)
        Label {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(title).foregroundStyle(Color.primary)
                if let subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(Color.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage)
                .resizable().scaledToFit()
                .frame(width: size * 0.68, height: size * 0.54)
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(tint.gradient, in: .rect(cornerRadius: size * 0.26))
                .accessibilityHidden(true)
        }
        .padding(.vertical, AppSpacing.xs)
    }
}
