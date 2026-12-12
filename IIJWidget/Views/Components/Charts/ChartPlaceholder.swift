import SwiftUI

struct ChartPlaceholder: View {
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.doc.horizontal").font(.title3)
            Text(text).font(.footnote)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 96, idealHeight: 160)
    }
}
