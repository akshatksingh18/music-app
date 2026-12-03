import SwiftUI
import WebKit

/// Puts the controller's single web view into SwiftUI. The view is never recreated, so the page
/// and its audio survive sheets and scene changes.
struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
