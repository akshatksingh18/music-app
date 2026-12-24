import SwiftUI
import WebKit

/// Puts the controller's single web view into SwiftUI inside a plain UIKit container, so SwiftUI
/// lays out an ordinary view and WebKit keeps its own gestures to itself. The web view is never
/// recreated, so the page and its audio survive sheets and scene changes.
struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView
    /// Behind the app's own screens: VoiceOver leaves the page out.
    let covered: Bool

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        webView.frame = container.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(webView)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        webView.accessibilityElementsHidden = covered
        // The page's own elements come from another process, which that alone does not cover.
        webView.scrollView.accessibilityElementsHidden = covered
    }
}
