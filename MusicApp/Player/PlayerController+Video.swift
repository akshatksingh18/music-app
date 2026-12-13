import SwiftUI
import WebKit

/// The player's Video view: the page's own video, shown in the artwork square. The single web
/// view moves into the player while the view is on and back behind the tabs when it is off;
/// `video.js` shows only the video and raises its quality, and the data saver takes over again
/// when it is off or the app leaves the front.
extension PlayerController {
    func setVideoShown(_ on: Bool) {
        guard on != videoShown else { return }
        videoShown = on
        if !on { PageHost.returnHome(webView) }
        applyVideoMode()
        record(on ? "Video view on" : "Video view off")
    }

    /// Tells the page whether to show the video: only while the view is on and the app is in
    /// front, or the video floats in Picture in Picture.
    func applyVideoMode() {
        let on = videoShown && (!pageAway || pictureInPicture)
        run("window.__musicApp && window.__musicApp.setVideoMode && window.__musicApp.setVideoMode(\(on))")
    }

    func videoLeftFront() { if videoShown { applyVideoMode() } }

    /// Floats the video over other apps, or brings it back (experimental: WebKit's presentation
    /// mode on the page's video; the page reports the result as a `pictureInPicture` event).
    func togglePictureInPicture() {
        run("window.__musicApp && window.__musicApp.togglePictureInPicture && window.__musicApp.togglePictureInPicture()")
        record("Picture in Picture asked")
    }

    func pictureInPictureChanged(_ on: Bool) {
        guard on != pictureInPicture else { return }
        pictureInPicture = on
        applyVideoMode()
    }
    func videoBackInFront() { if videoShown { applyVideoMode() } }
}

/// Where the main page's web view lives: its home container behind the tabs, or the player's
/// video square. Moving it with `addSubview` keeps it in the window, so the page plays on.
@MainActor
enum PageHost {
    static weak var home: UIView?

    static func place(_ webView: WKWebView, in container: UIView) {
        guard webView.superview !== container else { return }
        webView.frame = container.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(webView)
    }

    static func returnHome(_ webView: WKWebView) {
        guard let home else { return }
        place(webView, in: home)
        home.sendSubviewToBack(webView)
    }
}

/// The player's video square: takes the main web view once it is in the window and gives it
/// back before it leaves, so the page is never out of a window (where WebKit may pause it).
struct VideoSquare: UIViewRepresentable {
    let webView: WKWebView

    final class Square: UIView {
        weak var webView: WKWebView?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil, let webView { PageHost.place(webView, in: self) }
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            if newWindow == nil { giveBack() }
        }

        func giveBack() {
            guard let webView, webView.superview === self else { return }
            PageHost.returnHome(webView)
        }
    }

    func makeUIView(context: Context) -> Square {
        let square = Square()
        square.backgroundColor = .black
        square.clipsToBounds = true
        square.webView = webView
        return square
    }

    func updateUIView(_ uiView: Square, context: Context) {}

    static func dismantleUIView(_ uiView: Square, coordinator: ()) {
        uiView.giveBack()
    }
}
