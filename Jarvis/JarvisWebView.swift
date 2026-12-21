import SwiftUI
import WebKit

/// WKWebView che carica la pagina Jarvis di Cristian.
/// Ponte JavaScript -> nativo: la pagina può aggiornare la Dynamic Island con
///   window.JarvisNative.setState({ mode: "listening", title: "...", detail: "..." })
/// mode accettati: listening, thinking, speaking, timer (con minutes), action, idle.
/// Con { mode: "end" } la Live Activity si chiude.
struct JarvisWebView: UIViewRepresentable {
    let url: URL
    var onStateMessage: ([String: Any]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onStateMessage: onStateMessage)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Audio/voce dentro la pagina senza dover toccare play ogni volta.
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        // Ponte JS: window.JarvisNative.setState({...})
        let bridgeScript = WKUserScript(
            source: """
            window.JarvisNative = {
              setState: function (state) {
                window.webkit.messageHandlers.jarvis.postMessage(state);
              }
            };
            """,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(bridgeScript)
        config.userContentController.add(context.coordinator, name: "jarvis")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // Ricarica solo se l'URL impostato cambia davvero.
        if webView.url != url {
            webView.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKUIDelegate {
        let onStateMessage: ([String: Any]) -> Void

        init(onStateMessage: @escaping ([String: Any]) -> Void) {
            self.onStateMessage = onStateMessage
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard message.name == "jarvis",
                  let body = message.body as? [String: Any] else { return }
            DispatchQueue.main.async { self.onStateMessage(body) }
        }

        // Permesso microfono/camera per la pagina (Vista Viva, ascolto).
        // iOS chiede comunque il permesso all'utente la prima volta,
        // usando le descrizioni in Info.plist.
        func webView(_ webView: WKWebView,
                     requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                     initiatedByFrame frame: WKFrameInfo,
                     type: WKMediaCaptureType,
                     decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            decisionHandler(.grant)
        }
    }
}
