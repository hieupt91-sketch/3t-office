import SwiftUI
import WebKit
import OOXMLBridge

/// Màn hình một tài liệu: UI dùng chung (Doc/Sheet/Slide) trong WKWebView + engine OOXMLKit trong tiến trình.
/// Đóng màn hình (nút quay lại «Tài liệu») = đóng tài liệu; bridge và mọi handle được giải phóng cùng WebView.
struct DocumentScreen: View {
    let document: LibraryDocument
    let library: DocumentLibrary
    private let gate = SaveGate.bundled

    var body: some View {
        DocumentWebView(document: document, library: library)
            .ignoresSafeArea(.container, edges: .bottom)
            .navigationTitle(document.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if gate.isViewOnlyForAllEdits {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Label("Chỉ xem", systemImage: "eye")
                            .labelStyle(.titleAndIcon)
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(Color.yellow.opacity(0.35)))
                            .accessibilityIdentifier("viewOnlyBadge")
                            .accessibilityLabel("Chế độ chỉ xem")
                            .accessibilityHint(SaveGate.viewOnlyMessage)
                    }
                }
            }
    }
}

struct DocumentWebView: UIViewRepresentable {
    let document: LibraryDocument
    let library: DocumentLibrary

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        if let preloadURL = Bundle.main.webAppFile("platform/mobile/mobile-host-preload.js"),
           let preload = try? String(contentsOf: preloadURL, encoding: .utf8) {
            controller.addUserScript(WKUserScript(source: preload, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        controller.addUserScript(WKUserScript(source: Self.diagnostics, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.addUserScript(WKUserScript(source: Self.mobileStyles, injectionTime: .atDocumentEnd, forMainFrameOnly: true))

        let engine = OOXMLWebViewBridge()
        engine.install(into: controller, name: "ooxml")
        let files = MobileFilesBridge(initialDocument: document.url, library: library)
        files.install(into: controller, name: "mobileFiles")
        context.coordinator.retained = [engine, files]
        #if DEBUG
        let console = ConsoleRelay()
        controller.add(console, name: "vnoConsole")
        controller.addUserScript(WKUserScript(source: ConsoleRelay.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        context.coordinator.retained.append(console)
        #endif

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.setURLSchemeHandler(LocalWebSchemeHandler(), forURLScheme: "vno")
        let webView = WKWebView(frame: .zero, configuration: config)
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif
        webView.navigationDelegate = context.coordinator
        webView.accessibilityIdentifier = "documentWebView"
        let kind = document.kind?.rawValue ?? "writer"
        webView.load(URLRequest(url: URL(string: "vno://app/index.html?app=\(kind)&singleApp=1&openFile=1")!))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
        webView.configuration.userContentController.removeAllUserScripts()
        coordinator.retained.removeAll()
    }

    static let diagnostics = """
    window.addEventListener('error', function (e) {
      document.documentElement.dataset.vnoError = String(e.message || e.error || 'unknown');
    });
    window.addEventListener('unhandledrejection', function (e) {
      document.documentElement.dataset.vnoError = String((e.reason && e.reason.message) || e.reason || 'unhandled rejection');
    });
    """

    static let mobileStyles = """
    (function () {
      if (document.getElementById('vno-mobile-css')) return;
      var link = document.createElement('link');
      link.id = 'vno-mobile-css'; link.rel = 'stylesheet'; link.href = 'MobileWebApp.css';
      document.head.appendChild(link);
    })();
    """

    final class Coordinator: NSObject, WKNavigationDelegate {
        var retained: [AnyObject] = []

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript("document.documentElement.dataset.vnoError || ''") { value, _ in
                if let message = value as? String, !message.isEmpty { print("[VNOfficeMobile] Web UI error: \(message)") }
            }
        }

        /// Không cho WebView rời gói ứng dụng (ngoại tuyến): liên kết ngoài bị chặn.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let scheme = navigationAction.request.url?.scheme?.lowercased()
            decisionHandler(scheme == "vno" || scheme == "about" || scheme == "blob" || scheme == "data" ? .allow : .cancel)
        }
    }
}

#if DEBUG
/// Bản DEBUG: chuyển console.warn/error và lỗi JS của UI dùng chung ra log native (xcrun simctl launch --console).
final class ConsoleRelay: NSObject, WKScriptMessageHandler {
    static let script = """
    (function () {
      var post = function (level, args) {
        try { window.webkit.messageHandlers.vnoConsole.postMessage(level + ': ' + Array.prototype.map.call(args, function (a) {
          return a && a.stack ? a.stack : (typeof a === 'object' ? JSON.stringify(a) : String(a)); }).join(' ')); } catch (e) {}
      };
      ['warn', 'error', 'info'].forEach(function (level) {
        var original = console[level];
        console[level] = function () { post(level, arguments); return original.apply(console, arguments); };
      });
      window.addEventListener('error', function (e) { post('uncaught', [e.message + ' @' + e.filename + ':' + e.lineno]); });
      window.addEventListener('unhandledrejection', function (e) { post('rejection', [e.reason]); });
    })();
    """
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        print("[VNOfficeMobile JS] \(message.body)")
    }
}
#endif
