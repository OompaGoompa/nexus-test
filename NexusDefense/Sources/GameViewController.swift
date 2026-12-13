import UIKit
import WebKit

/// Shows the Nexus Defense HTML game, bundled in the app, in a full-screen web view.
/// The game itself is unchanged; this only hosts it like a native app.
final class GameViewController: UIViewController {
    static let backgroundColor = UIColor(red: 0x09 / 255, green: 0x17 / 255, blue: 0x21 / 255, alpha: 1)
    static let gameFile = "Nexus-Defense-v0.2"

    private var webView: WKWebView!
    private var gameFolder: URL!
    private var exportedFile: URL?

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .bottom }

    override func loadView() {
        let config = WKWebViewConfiguration()
        // The default store keeps localStorage on disk, so progress survives relaunches.
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.userContentController.addUserScript(Self.appShellScript)
        #if DEBUG
        // Copies page errors and console messages to the device log, for simulator checks.
        config.userContentController.add(DebugLogHandler(), name: "debugLog")
        config.userContentController.addUserScript(WKUserScript(source: """
        (function(){
          function send(kind, text){ try { webkit.messageHandlers.debugLog.postMessage(kind + ': ' + text); } catch (e) {} }
          window.addEventListener('error', function(e){ send('error', e.message + ' @' + e.lineno); });
          window.addEventListener('unhandledrejection', function(e){ send('rejection', String(e.reason)); });
          ['error','warn'].forEach(function(k){ var o = console[k]; console[k] = function(){ send(k, Array.from(arguments).join(' ')); o.apply(console, arguments); }; });
        })();
        """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        #endif

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = Self.backgroundColor
        webView.scrollView.backgroundColor = Self.backgroundColor
        // The page lays itself out around the notch and home bar with env(safe-area-inset-*).
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        webView.scrollView.alwaysBounceVertical = false
        webView.scrollView.alwaysBounceHorizontal = false
        webView.scrollView.pinchGestureRecognizer?.isEnabled = false
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsLinkPreview = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        if #available(iOS 16.4, *) {
            #if DEBUG
            webView.isInspectable = true
            #endif
        }
        self.webView = webView
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let page = Bundle.main.url(forResource: Self.gameFile, withExtension: "html", subdirectory: "Game") else {
            fatalError("Game file missing from the app bundle")
        }
        gameFolder = page.deletingLastPathComponent()
        webView.loadFileURL(page, allowingReadAccessTo: gameFolder)
    }

    /// Turns off page zoom, the long-press menu and text selection, which get in the way of play.
    private static let appShellScript: WKUserScript = {
        let source = """
        (function(){
          var meta = document.querySelector('meta[name=viewport]');
          if (!meta) { meta = document.createElement('meta'); meta.name = 'viewport'; document.head.appendChild(meta); }
          meta.setAttribute('content', 'width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover');
          var style = document.createElement('style');
          style.textContent = 'html{-webkit-text-size-adjust:100%;overscroll-behavior:none}' +
            'body{-webkit-user-select:none;user-select:none;-webkit-touch-callout:none}';
          document.head.appendChild(style);
        })();
        """
        return WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
    }()

    // MARK: Debug hooks for simulator screenshots (not in release builds)

    private func runDebugScript() {
        #if DEBUG
        guard let script = UserDefaults.standard.string(forKey: "runJS"), !script.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            // evaluateJavaScript is plain Objective-C API, so this needs no Swift WebKit overlay.
            let wrapped = "(async () => { try { \(script) } catch (e) { console.error('debug script: ' + e); } })(); true;"
            self?.webView.evaluateJavaScript(wrapped) { _, error in
                if let error { NSLog("NexusDefense debug script failed: \(error)") }
            }
        }
        #endif
    }

    // MARK: Helpers

    private func isInsideGame(_ url: URL) -> Bool {
        guard url.isFileURL, let folder = gameFolder else { return false }
        return url.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path)
    }

    private func presentShareSheet(for file: URL) {
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        topPresenter().present(sheet, animated: true)
    }

    private func topPresenter() -> UIViewController {
        var controller: UIViewController = self
        while let presented = controller.presentedViewController { controller = presented }
        return controller
    }
}

#if DEBUG
private final class DebugLogHandler: NSObject, WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        NSLog("NexusDefense page \(message.body)")
    }
}
#endif

// MARK: - Navigation: keep the game inside the app, open web links in Safari

extension GameViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        switch url.scheme?.lowercased() {
        case "file":
            decisionHandler(isInsideGame(url) ? .allow : .cancel)
        case "about", "blob", "data":
            decisionHandler(.allow)
        case "http", "https", "mailto":
            if navigationAction.navigationType == .linkActivated { UIApplication.shared.open(url) }
            decisionHandler(.cancel)
        default:
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.scrollView.pinchGestureRecognizer?.isEnabled = false
        runDebugScript()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // The game saves to localStorage as it goes, so a reload picks up where it left off.
        webView.reload()
    }
}

// MARK: - The game's "Exporter" button saves a file: hand it to the iOS share sheet

extension GameViewController: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let name = suggestedFilename.isEmpty ? "nexus-defense-sauvegarde.json" : suggestedFilename
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent((name as NSString).lastPathComponent)
        try? FileManager.default.removeItem(at: destination)
        exportedFile = destination
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = exportedFile else { return }
        DispatchQueue.main.async { self.presentShareSheet(for: file) }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        showAlert(message: "L’export n’a pas pu être créé.") { }
    }
}

// MARK: - The game's confirm() and alert() dialogs

extension GameViewController: WKUIDelegate {
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        showAlert(message: message, done: completionHandler)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Annuler", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        guard viewIfLoaded?.window != nil else { completionHandler(false); return }
        topPresenter().present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Annuler", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(alert.textFields?.first?.text) })
        guard viewIfLoaded?.window != nil else { completionHandler(nil); return }
        topPresenter().present(alert, animated: true)
    }

    /// Links that try to open a new window load in Safari instead.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            UIApplication.shared.open(url)
        }
        return nil
    }

    private func showAlert(message: String, done: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in done() })
        guard viewIfLoaded?.window != nil else { done(); return }
        topPresenter().present(alert, animated: true)
    }
}
