package dev.nairolf.schulpult.nativepreview

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.fromHtml
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import java.io.ByteArrayInputStream

/** Öffnet nur http(s) und nie eine Adresse mit Token. */
internal fun openWeb(context: Context, url: String): Boolean = SafePage.webLink(url)?.let { link ->
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link))) }.isSuccess
} == true

/** Kurzer Text von Eduvidual mit Formatierung und Links, ohne Bilder. */
@Composable
internal fun HtmlText(html: String, modifier: Modifier = Modifier, style: TextStyle = MaterialTheme.typography.bodyMedium, color: Color = sp.text1) {
    val context = LocalContext.current
    val accent = sp.accent
    val value = remember(html, accent, context) {
        val parsed = AnnotatedString.fromHtml(SafePage.clean(html), TextLinkStyles(SpanStyle(color = accent, textDecoration = TextDecoration.Underline))) { link -> (link as? LinkAnnotation.Url)?.let { openWeb(context, it.url) } }
        parsed.subSequence(0, parsed.text.indexOfLast { !it.isWhitespace() } + 1)
    }
    if (value.isNotEmpty()) Text(value, modifier, color = color, style = style)
}

/** Brücke der Testseite. Nach dem Seitenwechsel kommt von der alten Seite nichts mehr an. */
internal class QuizBridge(private val view: WebView, private val onMessage: (kind: String, json: String) -> Unit) {
    @Volatile var alive = true
    @JavascriptInterface
    fun post(kind: String, json: String) {
        if (json.length <= 4_000_000) view.post { if (alive) onMessage(kind, json) }
    }
}

private class SafeView(context: Context) : WebView(context) { var bridge: QuizBridge? = null; var shown: String? = null }
private fun nothing() = WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))

/**
 * Zeigt ein Dokument aus [SafePage] ohne Netz und ohne Dateizugriff; Links öffnen den Browser. Skripte laufen nur mit
 * [onMessage], also nur auf der Testseite, und dort nur die beiden eigenen (Content-Security-Policy).
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
internal fun SafeWebView(html: String, modifier: Modifier = Modifier, onMessage: ((kind: String, json: String) -> Unit)? = null) {
    val canvas = sp.canvas.toArgb()
    val message by rememberUpdatedState(onMessage)
    var restarts by remember { mutableIntStateOf(0) }
    key(restarts, onMessage != null) {
        AndroidView(
            modifier = modifier,
            factory = { context ->
                SafeView(context).apply {
                    layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
                    settings.apply {
                        javaScriptEnabled = onMessage != null
                        allowFileAccess = false; allowContentAccess = false; blockNetworkLoads = true; domStorageEnabled = false; setGeolocationEnabled(false)
                        textZoom = 100 // Die Schriftgröße des Systems steckt schon im CSS.
                    }
                    webViewClient = object : WebViewClient() {
                        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean { if (request.hasGesture()) openWeb(context, request.url.toString()); return true }
                        override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? = if (request.url.scheme == "data") null else nothing()
                        // Der Renderer kann bei Speichermangel beendet werden; ohne das stürzte die App mit ab.
                        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean { restarts++; return true }
                    }
                    if (onMessage != null) QuizBridge(this) { kind, json -> message?.invoke(kind, json) }.let { bridge = it; addJavascriptInterface(it, SafePage.BRIDGE) }
                }
            },
            update = { view ->
                view.setBackgroundColor(canvas)
                if (view.shown != html) { view.shown = html; view.loadDataWithBaseURL(null, html, "text/html", "utf-8", null) }
            },
            onRelease = { view -> view.bridge?.alive = false; view.destroy() },
        )
    }
}

@Composable
internal fun pageCss(): String { val scale = LocalDensity.current.fontScale; val colors = sp; return remember(colors, scale) { SafePage.css(colors, scale) } }

/** Eine ganze Seite aus Eduvidual: der Text sofort, die Bilder kommen nach. */
@Composable
internal fun HtmlPage(hub: SchoolHub, session: SchoolSession, html: String, text: Copy, modifier: Modifier = Modifier, base: String = "") {
    val css = pageCss()
    val images by produceState(emptyMap<String, String>(), html, base) { value = hub.images(session, html, base) }
    val page = remember(html, css, images, text) { SafePage.document(SafePage.clean(html, images), css, if (text.english) "en" else "de") }
    SafeWebView(page, modifier)
}

/** Ob eine Adresse auf dem eigenen Eduvidual liegt. */
internal fun onEduvidual(url: Uri) = url.scheme == "https" && url.host?.lowercase() in setOf("www.eduvidual.at", "eduvidual.at") && url.userInfo == null

/**
 * Aktivitäten ohne eigene Ansicht. Die Seite bleibt auf dem eigenen Eduvidual; angemeldet wird dort von Hand, die App füllt nichts aus.
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
internal fun EduWebScreen(url: String, title: String, text: Copy, onBack: () -> Unit) {
    val context = LocalContext.current
    var view by remember { mutableStateOf<WebView?>(null) }
    var outside by remember { mutableStateOf<String?>(null) }
    var noBrowser by remember { mutableStateOf(false) }
    var restarts by remember { mutableIntStateOf(0) }
    fun external(target: String) { noBrowser = !openWeb(context, target) }
    BackHandler { view?.takeIf { it.canGoBack() }?.goBack() ?: onBack() }
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(title, text("Seite auf Eduvidual", "Page on Eduvidual")) {
            IconButton(onBack) { Icon(Ico.back, text("Zurück", "Back"), tint = sp.onHeader) }
            IconButton({ view?.reload() }) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.onHeader) }
            IconButton({ external(view?.url?.takeIf { onEduvidual(Uri.parse(it)) } ?: url) }) { Icon(Ico.openInNew, text("Im Browser öffnen", "Open in browser"), tint = sp.onHeader) }
        }
        val pad = Modifier.padding(sp.page(top = 8.dp, bottom = 4.dp))
        if (noBrowser) Banner(text("Kein Browser gefunden.", "No browser found."), error = true, modifier = pad)
        outside?.let { target ->
            Banner(text("Diese Adresse liegt außerhalb von Eduvidual und öffnet nur im Browser, auch die Anmeldung über das Bildungsportal.", "This address is outside Eduvidual and only opens in the browser, including sign-in via Bildungsportal."), modifier = pad) {
                TextButton({ outside = null; external(target) }) { Text(text("Browser", "Browser"), color = sp.accent) }
            }
        }
        key(restarts) {
            AndroidView(
                modifier = Modifier.weight(1f).fillMaxWidth(),
                factory = { ctx ->
                    WebView(ctx).apply {
                        layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
                        settings.apply { javaScriptEnabled = true; domStorageEnabled = true; allowFileAccess = false; allowContentAccess = false; setGeolocationEnabled(false); setSupportMultipleWindows(false); useWideViewPort = true; loadWithOverviewMode = true }
                        webViewClient = object : WebViewClient() {
                            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                                if (onEduvidual(request.url)) return false
                                if (request.isForMainFrame) outside = request.url.toString()
                                return request.isForMainFrame || request.url.scheme != "https"
                            }
                            // Auch ein abgeschicktes Formular darf die Seite nicht auf einen anderen Rechner führen.
                            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                                if (!request.isForMainFrame || onEduvidual(request.url)) return null
                                val target = "${request.url.scheme}://${request.url.host}/"
                                view.post { outside = target }
                                return nothing()
                            }
                            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean { restarts++; return true }
                        }
                        setDownloadListener { target, _, _, _, _ -> external(target) }
                        view = this
                        loadUrl(url)
                    }
                },
                onRelease = { it.destroy(); if (view === it) view = null },
            )
        }
    }
}
