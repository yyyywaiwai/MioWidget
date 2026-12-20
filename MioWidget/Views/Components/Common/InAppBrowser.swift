import SafariServices
import SwiftUI

/// Web ページをアプリ内の Safari で開く。
/// シートの表示中やウィジェットから開いたときも、同じウィンドウの最前面の画面から表示する。
@MainActor
final class InAppBrowser {
    fileprivate weak var anchor: UIView?

    /// http(s) 以外の URL や、表示先のウィンドウがまだない場合は `false` を返す。
    @discardableResult
    func open(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              var top = anchor?.window?.rootViewController else { return false }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }

        let configuration = SFSafariViewController.Configuration()
        configuration.barCollapsingEnabled = true
        let browser = SFSafariViewController(url: url, configuration: configuration)
        browser.dismissButtonStyle = .close

        // 表示中のブラウザは重ねずに置き換える。
        if top is SFSafariViewController, let presenter = top.presentingViewController {
            presenter.dismiss(animated: false) { presenter.present(browser, animated: true) }
        } else {
            top.present(browser, animated: true)
        }
        return true
    }
}

extension View {
    /// この画面以下の `openURL` で開く Web ページを、アプリ内ブラウザで表示する。
    func opensWebLinksInApp() -> some View {
        modifier(InAppBrowserLinks())
    }

    /// `InAppBrowser` が表示先のウィンドウを見つけられるよう、目印のビューを置く。
    func inAppBrowserAnchor(_ browser: InAppBrowser) -> some View {
        background(InAppBrowserAnchor(browser: browser).allowsHitTesting(false).accessibilityHidden(true))
    }
}

private struct InAppBrowserLinks: ViewModifier {
    @State private var browser = InAppBrowser()

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                browser.open(url) ? .handled : .systemAction
            })
            .inAppBrowserAnchor(browser)
    }
}

private struct InAppBrowserAnchor: UIViewRepresentable {
    let browser: InAppBrowser

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        browser.anchor = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        browser.anchor = view
    }
}
