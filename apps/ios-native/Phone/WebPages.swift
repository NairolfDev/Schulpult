import CryptoKit
import SwiftUI
import WebKit

extension SafePage {
    /// Aussehen einer Seite im gewählten Look.
    @MainActor static func css(_ scheme: ColorScheme) -> String {
        css(look: Theme.paint.look, amoled: Theme.paint.amoled, dark: scheme == .dark)
    }
}

/// Zeigt ein Dokument aus `SafePage`: ohne Skripte, ohne Netz, Links öffnen den Browser.
struct SafePageView: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.navigationDelegate = context.coordinator
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard context.coordinator.shown != html else { return }
        context.coordinator.shown = html
        view.loadHTMLString(html, baseURL: nil)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var shown = ""

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            if navigationAction.navigationType == .other, navigationAction.request.url?.absoluteString == "about:blank" { return .allow }
            if navigationAction.navigationType == .linkActivated { WebLink.open(navigationAction.request.url) }
            return .cancel
        }
    }
}

/// Links aus fremden Seiten: nur Webadressen, immer im Browser.
@MainActor
enum WebLink {
    static func open(_ url: URL?) {
        guard let url, ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return }
        UIApplication.shared.open(url)
    }
}

/// Seite auf Eduvidual, die es in der App nicht gibt. Bleibt auf dem eigenen Eduvidual; angemeldet wird dort, die App füllt nichts aus.
struct EduvidualBrowserView: View {
    @Environment(SchoolData.self) private var data
    let title: String
    let url: URL
    let language: String

    var body: some View {
        VStack(spacing: 0) {
            Text(language == "en" ? "This page runs on Eduvidual. You may have to sign in there once." : "Diese Seite läuft auf Eduvidual. Eventuell musst du dich dort einmal anmelden.")
                .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 8)
            EduvidualWebPage(url: url, store: EduvidualBrowserStore.of(profile: data.keepFiles ? data.scope : ""))
        }
        .background(Theme.canvas)
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Link(destination: url) { Label(language == "en" ? "Open in browser" : "Im Browser öffnen", systemImage: "safari") }
            }
        }
    }
}

/// Anmeldung im eingebauten Browser, je Profil getrennt: Ein Profilwechsel zeigt nie das Konto des anderen.
@MainActor
enum EduvidualBrowserStore {
    private static func id(_ profile: String) -> UUID {
        let bytes = Array(Insecure.MD5.hash(data: Data(profile.utf8)))
        return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }

    /// Ohne gemerkte Anmeldung bleibt auch hier nichts auf dem Gerät.
    static func of(profile: String) -> WKWebsiteDataStore { profile.isEmpty ? .nonPersistent() : WKWebsiteDataStore(forIdentifier: id(profile)) }

    static func clear(profile: String) async {
        guard !profile.isEmpty else { return }
        await of(profile: profile).removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }
}

private struct EduvidualWebPage: UIViewRepresentable {
    let url: URL
    let store: WKWebsiteDataStore

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        if EduvidualSite.isOwn(url) { view.load(URLRequest(url: url)) }
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            let url = navigationAction.request.url
            if EduvidualSite.isOwn(url) || url?.scheme == "about" { return .allow }
            // Fremde Seiten öffnen im Browser, eingebettete fremde Rahmen gar nicht.
            if navigationAction.targetFrame?.isMainFrame != false { WebLink.open(url) }
            return .cancel
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            if navigationResponse.canShowMIMEType { return .allow }
            WebLink.open(navigationResponse.response.url)
            return .cancel
        }

        /// `target="_blank"`: gleiche Ansicht statt eines neuen Fensters.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if EduvidualSite.isOwn(navigationAction.request.url) { webView.load(navigationAction.request) } else { WebLink.open(navigationAction.request.url) }
            return nil
        }
    }
}
