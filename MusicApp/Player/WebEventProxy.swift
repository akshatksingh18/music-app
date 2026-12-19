import Foundation
import WebKit

/// WebKit's delegate and message handler, forwarded as closures. WebKit keeps the message
/// handler strongly, so the controller is reached only through these weakly capturing closures.
@MainActor
final class WebEventProxy: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    var onMessage: ((Any) -> Void)?
    /// A new page replaced the last one (not an in-page move to another song).
    var onCommit: (() -> Void)?
    var onFinish: (() -> Void)?
    var onFail: ((Error) -> Void)?
    var onCrash: (() -> Void)?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        onMessage?(message.body)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        onCommit?()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onFinish?()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        onCrash?()
    }

    /// Links that open a new window (sign-in pop-ups, target=_blank) load in the same view.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
        return nil
    }

    private func report(_ error: Error) {
        let nsError = error as NSError
        // A navigation replaced by another one is not a failure.
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        onFail?(error)
    }
}
