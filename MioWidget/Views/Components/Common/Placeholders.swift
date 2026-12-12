import SwiftUI

struct EmptyStateView<Actions: View>: View {
    let title, message, systemImage: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage).font(.system(.headline, design: .rounded, weight: .bold))
        } description: {
            Text(message)
        } actions: {
            actions()
        }
    }
}
