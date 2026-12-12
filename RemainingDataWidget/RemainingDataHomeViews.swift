import SwiftUI

extension RemainingDataPresentation {
    func home(small: Bool) -> some View {
        VStack(alignment: .leading, spacing: small ? 10 : 14) {
            HStack(spacing: small ? 6 : 10) {
                if !small {
                    HStack(spacing: 8) {
                        Image(systemName: "simcard.fill").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        Text(title).font(.system(.headline, design: .rounded, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: small ? 0 : nil)
                refreshControls
            }
            if small && (isRefreshing || service == nil) {
                VStack(spacing: isRefreshing ? 8 : 6) {
                    if isRefreshing { ProgressView().scaleEffect(0.8) } else { noDataIcon }
                    Text(isRefreshing ? "更新中" : "データ未取得")
                        .font(.system(.caption, design: .rounded, weight: .medium)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                HStack(spacing: small ? nil : 16) {
                    if !small { summary }
                    Spacer(minLength: small ? 0 : nil)
                    if let service {
                        circularMeter(service, size: small ? 100 : 88)
                    } else {
                        Circle().stroke(Color.primary.opacity(0.08), lineWidth: 10)
                            .overlay { noDataIcon }.frame(width: 88, height: 88)
                    }
                    if small { Spacer(minLength: 0) }
                }
            }
            if small { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding()
    }

    private var noDataIcon: some View {
        Image(systemName: "antenna.radiowaves.left.and.right.slash").font(.system(size: 24)).foregroundStyle(.tertiary)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: service == nil ? 4 : 8) {
            if let service {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    gigabytes(service.remainingGB, size: 32)
                    Text("GB").font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .monospacedDigit()
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10)).foregroundStyle(.tertiary)
                    Text(entry.snapshot?.fetchedAt ?? entry.date, format: .dateTime.hour().minute())
                        .font(.system(.caption2, design: .rounded)).foregroundStyle(.secondary)
                }
            } else {
                Text("データ未取得").font(.system(.headline, design: .rounded)).foregroundStyle(.secondary)
                Text("アプリで最新取得を実行").font(.system(.caption2, design: .rounded)).foregroundStyle(.tertiary)
            }
        }
    }
}
