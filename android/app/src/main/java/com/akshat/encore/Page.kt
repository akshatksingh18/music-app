package com.akshat.encore

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.MutableContextWrapper
import android.net.ConnectivityManager
import android.net.Network
import android.net.Uri
import android.view.View
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import java.io.ByteArrayInputStream
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout
import org.json.JSONArray
import org.json.JSONObject

/**
 * The hidden YouTube Music page everything comes from: it plays the music and answers the app's
 * requests with its own session, through the page scripts shared with the iPhone app (`Web/`).
 */
@SuppressLint("StaticFieldLeak")
object Page {
    const val ORIGIN = "https://music.youtube.com"
    private val scripts = listOf("core", "adprune", "background", "api", "bridge", "adskip", "datasaver", "skips", "speed")

    var web: PlayingWebView? by mutableStateOf(null)
        private set
    var ready by mutableStateOf(false)
        private set
    var problem by mutableStateOf<String?>(null)
        private set
    /** Whether the page has gone somewhere to go back from (Google's sign-in). */
    var canGoBack by mutableStateOf(false)
        private set
    /** Counts the times the page came back after not opening, so what failed loads again. */
    var recovered by mutableIntStateOf(0)
        private set
    private var failed = false
    private var watching = false
    private var host: MutableContextWrapper? = null
    private val answers = HashMap<Int, CompletableDeferred<String>>()
    private var asked = 0
    private val blocked by lazy {
        val rules = JSONArray(asset("blocklist.json"))
        rules.list().mapNotNull { (it as? JSONObject)?.obj("trigger")?.str("url-filter")?.let(::Regex) }
    }

    /** The page, made on first use and kept when the screen closes; it lives in the newest activity. */
    fun attach(activity: Context) {
        val wrapper = host ?: MutableContextWrapper(Encore.app).also { host = it }
        wrapper.baseContext = activity
        if (web == null) create(wrapper)
    }

    /** Started from outside the app (alarm, tile, widget), before any screen. */
    fun attachIfNeeded() { if (web == null) attach(Encore.app) }

    fun detach(activity: Context) {
        if (host?.baseContext === activity) host?.baseContext = Encore.app
    }

    private fun create(context: Context) {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT) || !WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            problem = "Update Android System WebView in the Play Store, then open Encore again."
            return
        }
        val view = PlayingWebView(context)
        prepare(view)
        view.webViewClient = Client()
        view.webChromeClient = WebChromeClient()
        script(view, "window.__musicAppConfig = { adRemoval: ${Encore.prefs.getBoolean("adRemoval", true)}, version: '${BuildInfo.version}' };", scripts, "", ::receive)
        web = view
        view.loadUrl(ORIGIN)
        reopenWhenOnline()
    }

    /** Opened without internet, the page opens by itself once there is some. */
    private fun reopenWhenOnline() {
        if (watching) return
        watching = true
        Encore.app.getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                Encore.scope.launch { delay(1500); if (problem != null && web != null) reload() }
            }
        })
    }

    /** The page's last lines, for the log in Settings; kept only while the app runs. */
    val log = androidx.compose.runtime.mutableStateListOf<String>()
    fun note(text: String) { android.util.Log.i("Encore", "Page: $text"); log.add(java.time.LocalTime.now().withNano(0).toString() + "  " + text); if (log.size > 200) log.removeAt(0) }

    /** Ad removal changed: the page opens again with the new setting. */
    fun remake() { web?.let { (it.parent as? android.view.ViewGroup)?.removeView(it); it.destroy() }; web = null; ready = false; host?.let { create(it) } }

    fun reload() {
        problem = null
        ready = false
        web?.loadUrl(ORIGIN)
    }

    fun run(script: String) {
        web?.evaluateJavascript("window.__musicApp && ($script);", null)
    }

    /** What the page says about a song that does not start. */
    suspend fun why(): JSONObject? {
        val answer = CompletableDeferred<String>()
        (web ?: return null).evaluateJavascript("window.__encoreWhy && window.__encoreWhy()") { answer.complete(it) }
        return kotlinx.coroutines.withTimeoutOrNull(5000) { runCatching { JSONObject(answer.await()) }.getOrNull() }
    }

    fun command(name: String, value: Double? = null) = run("window.__musicApp.command('$name'${value?.let { ", $it" } ?: ""})")

    /** YouTube Music's answer to one of the requests its own page makes. */
    suspend fun request(endpoint: String, body: JSONObject): JSONObject {
        withTimeout(25_000) { while (!ready) { problem?.let { throw PageError(it) }; delay(100) } }
        val id = ++asked
        val answer = CompletableDeferred<String>()
        answers[id] = answer
        try {
            val send = "(m) => encoreNative.postMessage(JSON.stringify(m))"
            web?.evaluateJavascript(
                "(() => { const send = $send; Promise.resolve().then(() => window.__musicApp.request(${JSONObject.quote(endpoint)}, $body))" +
                    ".then((text) => send({ type: 'answer', id: $id, text }), (e) => send({ type: 'answer', id: $id, error: String(e && e.message || e) })); })();",
                null,
            )
            val text = withTimeout(20_000) { answer.await() }
            return kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { JSONObject(text) }
        } finally {
            answers.remove(id)
        }
    }

    private fun receive(message: JSONObject) {
        when (message.str("type")) {
            "answer" -> {
                val waiting = answers[message.optInt("id")] ?: return
                message.str("text")?.let { waiting.complete(it) } ?: waiting.completeExceptionally(PageError(message.str("error") ?: "No answer"))
            }
            "state" -> Player.report(message)
            "event" -> Player.event(message.str("name") ?: "", message.opt("detail"))
            "log" -> note(message.str("text") ?: "")
        }
    }

    /** The page's own file, or a newer tested one kept from GitHub. */
    private fun asset(name: String) = PageScripts.text(name) ?: Encore.app.assets.open(name).bufferedReader().use { it.readText() }

    /** Whether the app shows, which its own background work waits for. */
    var front = false

    /** A second page of the same session for `Fetcher`, always muted; it reports when it is ready. */
    @SuppressLint("RequiresFeature")
    fun downloadPage(tell: (JSONObject) -> Unit): PlayingWebView? {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) return null
        val view = PlayingWebView(host ?: return null)
        prepare(view)
        view.webViewClient = object : Client() {
            override fun onPageStarted(view: WebView, url: String, favicon: android.graphics.Bitmap?) = tell(JSONObject().put("type", "page").put("ready", false))
            override fun onPageFinished(view: WebView, url: String) { if (Uri.parse(url).host == "music.youtube.com") tell(JSONObject().put("type", "page").put("ready", true)) }
            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) { if (request.isForMainFrame) tell(JSONObject().put("type", "page").put("ready", false).put("problem", "the page did not load")) }
            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean { tell(JSONObject().put("type", "page").put("ready", false).put("problem", "Android ended the page")); Fetcher.rest(); return true }
        }
        val more = listOf("offline", "download", "sabrlib", "sabrtest", "wholefile")
        script(view, "window.__musicAppConfig = { adRemoval: true, version: '${BuildInfo.version}', downloader: true, wholeFile: true };", scripts + more, "window.__musicApp && window.__musicApp.setBackground(false);", tell)
        return view
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun prepare(view: WebView) {
        view.setBackgroundColor(0xFF121212.toInt())
        view.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            mediaPlaybackRequiresUserGesture = false
            allowFileAccess = false
            allowContentAccess = false
        }
        CookieManager.getInstance().setAcceptThirdPartyCookies(view, true)
    }

    @SuppressLint("RequiresFeature")
    private fun script(view: WebView, config: String, names: List<String>, last: String, tell: (JSONObject) -> Unit) {
        val origins = setOf(ORIGIN)
        WebViewCompat.addWebMessageListener(view, "encoreNative", origins) { _, message, _, isMainFrame, _ ->
            if (isMainFrame) message.data?.let { runCatching { tell(JSONObject(it)) }.onFailure { failed -> android.util.Log.w("Encore", "A page message was not read", failed) } }
        }
        WebViewCompat.addDocumentStartJavaScript(view, (listOf(asset("android.js"), config) + names.map { asset("$it.js") } + last).joinToString("\n;\n"), origins)
    }

    private open class Client : WebViewClient() {
        override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
            val url = request.url.toString()
            return if (blocked.any { it.containsMatchIn(url) }) WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0))) else null
        }

        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            // The page and Google's sign-in stay here; anything else opens in the phone's own apps.
            val host = request.url.host ?: ""
            val scheme = request.url.scheme
            if (!request.isForMainFrame) return false
            val ours = scheme == "https" && (host == "youtube.com" || host.endsWith(".youtube.com") || host.startsWith("accounts.google.") || host == "myaccount.google.com")
            if (ours) return false
            if (scheme == "https" && request.hasGesture()) {
                runCatching { Encore.app.startActivity(Intent(Intent.ACTION_VIEW, request.url).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            }
            return true
        }

        override fun onPageStarted(view: WebView, url: String, favicon: android.graphics.Bitmap?) {
            ready = false
        }

        override fun onPageFinished(view: WebView, url: String) {
            canGoBack = view.canGoBack()
            if (Uri.parse(url).host != "music.youtube.com") return
            view.evaluateJavascript("!!(window.__musicApp && window.ytcfg)") { ok ->
                if (ok == "true") {
                    ready = true
                    problem = null
                    if (failed) { failed = false; recovered++ }
                    Player.pageReady()
                } else {
                    failed = true
                    problem = "YouTube Music did not open. Check the connection and try again."
                }
            }
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (request.isForMainFrame) problem = "YouTube Music did not open: ${error.description}"
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            (view.parent as? android.view.ViewGroup)?.removeView(view)
            view.destroy()
            web = null
            ready = false
            host?.let { create(it) }
            return true
        }
    }
}

class PageError(message: String) : Exception(message)

object BuildInfo {
    val version: String by lazy { Encore.app.packageManager.getPackageInfo(Encore.app.packageName, 0).versionName ?: "" }
}

/** A web view that never hears it is hidden, so the music goes on behind other apps and the lock screen. */
class PlayingWebView(context: Context) : WebView(context) {
    override fun onWindowVisibilityChanged(visibility: Int) = super.onWindowVisibilityChanged(View.VISIBLE)
}
