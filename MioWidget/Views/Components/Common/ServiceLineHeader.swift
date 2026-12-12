import SwiftUI

struct ServiceLineHeader: View {
    let number: Int?
    let phone: String?
    let hidePhoneOnScreenshot: Bool
    let colors: [Color]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AppSpacing.sm) { identity }
            VStack(alignment: .leading, spacing: AppSpacing.xs) { identity }
        }
    }

    @ViewBuilder private var identity: some View {
        SectionHeader(title: number.map { "回線\($0)" } ?? "回線", systemImage: "simcard.fill", gradientColors: colors)
        if let phone {
            ScreenshotProtectedText(text: phone, foregroundStyle: .secondary, isProtected: hidePhoneOnScreenshot)
        }
    }
}
