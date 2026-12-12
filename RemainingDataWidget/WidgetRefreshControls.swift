import AppIntents
import SwiftUI

extension RemainingDataPresentation {
    @ViewBuilder var refreshControls: some View {
        if showsSuccess { statusBadge(success: true) }
        if isRefreshing { statusBadge(success: false) }
        Button(intent: RefreshWidgetIntent()) {
            Image(systemName: "arrow.clockwise").font(.caption)
                .symbolEffect(.pulse, isActive: isRefreshing)
        }
        .buttonStyle(.plain).padding(6)
        .background(Color.primary.opacity(0.06), in: Circle())
        .overlay(Circle().stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
        .accessibilityLabel("データ更新")
    }

    private func statusBadge(success: Bool) -> some View {
        let fill = success ? AnyShapeStyle(Color.green.opacity(0.12)) : AnyShapeStyle(.ultraThinMaterial)
        let border = success ? Color.green.opacity(0.3) : .white.opacity(0.2)
        return HStack(spacing: 4) {
            if success {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 10))
            } else {
                ProgressView().scaleEffect(0.5).frame(width: 12, height: 12)
            }
            Text(success ? "完了" : "更新中").font(.system(.caption2, design: .rounded, weight: .semibold))
        }
        .foregroundStyle(success ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(fill, in: Capsule())
        .overlay(Capsule().stroke(border, lineWidth: 0.5))
    }
}
