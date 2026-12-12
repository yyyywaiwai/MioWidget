import SwiftUI
import UIKit

struct ScreenshotProtectedText: View {
    let text: String
    var foregroundStyle: Color = .primary
    let isProtected: Bool

    var body: some View {
        if isProtected {
            ProtectedPhoneNumber(text: text, color: foregroundStyle).fixedSize()
        } else {
            Text(text).font(.subheadline).foregroundStyle(foregroundStyle)
        }
    }
}

private struct ProtectedPhoneNumber: UIViewRepresentable {
    let text: String
    let color: Color

    func makeUIView(context: Context) -> SecureLabel {
        let view = SecureLabel()
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentCompressionResistancePriority(.required, for: .horizontal)
        view.field.isSecureTextEntry = true
        view.field.isUserInteractionEnabled = false
        view.field.textColor = .clear
        view.field.pin(to: view)
        DispatchQueue.main.async { [weak view] in
            guard let view else { return }
            view.field.layoutIfNeeded()
            // セキュアコンテナがない OS でも電話番号自体は表示する。
            view.label.pin(to: view.field.secureCanvas ?? view)
        }
        return view
    }

    func updateUIView(_ view: SecureLabel, context: Context) {
        view.field.text = text
        view.field.font = .preferredFont(forTextStyle: .subheadline)
        view.label.text = text
        view.label.font = view.field.font
        view.label.textColor = UIColor(color)
        view.invalidateIntrinsicContentSize()
    }

    final class SecureLabel: UIView {
        let field = UITextField()
        let label = UILabel()
        override var intrinsicContentSize: CGSize { label.intrinsicContentSize }
    }
}

private extension UIView {
    var secureCanvas: UIView? {
        if type(of: self).description().contains("CanvasView") { return self }
        return subviews.lazy.compactMap { $0.secureCanvas }.first
    }

    func pin(to parent: UIView) {
        translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(self)
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: parent.topAnchor), bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            leadingAnchor.constraint(equalTo: parent.leadingAnchor), trailingAnchor.constraint(equalTo: parent.trailingAnchor)
        ])
    }
}
