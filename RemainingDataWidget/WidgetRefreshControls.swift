import AppIntents
import SwiftUI

extension RemainingDataPresentation {
    var refreshButton: some View {
        Button(intent: RefreshWidgetIntent()) {
            Image(systemName: isRefreshing ? "hourglass" : showsSuccess ? "checkmark" : "arrow.clockwise")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isRefreshing ? Color.accentColor : showsSuccess ? Color.green : .primary)
                .frame(width: 28, height: 28)
                .background(Color.primary.opacity(0.065), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isRefreshing)
        .accessibilityLabel(isRefreshing ? "更新中" : showsSuccess ? "更新完了" : "データを更新")
    }
}
