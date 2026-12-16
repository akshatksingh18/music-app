import SwiftUI
import WebKit

/// Puts the controller's single web view into SwiftUI inside a plain UIKit container, so SwiftUI
/// lays out an ordinary view and WebKit keeps its own gestures to itself. The web view is never
/// recreated, so the page and its audio survive sheets and scene changes.
struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        webView.frame = container.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(webView)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
