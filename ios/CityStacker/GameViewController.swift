import UIKit
import WebKit

final class GameViewController: UIViewController {
    let saves: SaveStore
    private(set) var webView: WKWebView!

    init(saves: SaveStore) {
        self.saves = saves
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    // The Stack button sits near the bottom edge, so a stray swipe shouldn't leave the game.
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .bottom }

    override func loadView() {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(GameFiles(), forURLScheme: GameFiles.scheme)
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsInlineMediaPlayback = true
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "app")

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = UIColor(named: "LaunchBackground")
        webView.allowsLinkPreview = false
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        saves.keepPrevious()
        loadGame()
    }

    private func loadGame() {
        // The save is handed to bridge.js, which puts it in place before the game's own code runs.
        let source = try! String(contentsOf: Bundle.main.url(forResource: "bridge", withExtension: "js")!, encoding: .utf8)
        let json = String(decoding: try! JSONEncoder().encode(saves.values), as: UTF8.self)
        let scripts = webView.configuration.userContentController
        scripts.removeAllUserScripts()
        scripts.addUserScript(WKUserScript(source: "(\(source))(\(json));", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        webView.load(URLRequest(url: GameFiles.start))
    }

    // MARK: - Things the game can ask for

    private func buzz(_ pattern: [Int]) {
        if pattern.count > 1 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            let ms = pattern.first ?? 0
            UIImpactFeedbackGenerator(style: ms <= 12 ? .light : ms <= 22 ? .medium : .heavy).impactOccurred()
        }
    }

    private func share(_ body: [String: Any], reply: @escaping (Any?, String?) -> Void) {
        var items: [Any] = []
        if let image = body["image"] as? String, let data = Data(base64Encoded: image), let photo = UIImage(data: data) {
            items.append(photo)
        }
        if let text = body["text"] as? String, !text.isEmpty { items.append(text) }
        if let link = body["url"] as? String, let url = URL(string: link) { items.append(url) }
        guard !items.isEmpty, presentedViewController == nil else { return reply(nil, "unavailable") }

        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, done, _, _ in reply(done, nil) }
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 1, height: 1)
        present(sheet, animated: true)
    }
}

extension GameViewController: WKScriptMessageHandlerWithReply {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any], let action = body["do"] as? String else {
            return reply(nil, "bad message")
        }
        switch action {
        case "save":
            if let key = body["key"] as? String { saves.set(key, body["value"] as? String) }
            reply(true, nil)
        case "buzz":
            buzz((body["pattern"] as? [NSNumber])?.map(\.intValue) ?? [])
            reply(true, nil)
        case "copy":
            UIPasteboard.general.string = body["text"] as? String
            reply(true, nil)
        case "share":
            share(body, reply: reply)
        default:
            reply(nil, "unknown action")
        }
    }
}

extension GameViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, url.scheme != GameFiles.scheme else { return decisionHandler(.allow) }
        decisionHandler(.cancel)
        if url.scheme == "https", action.navigationType == .linkActivated { UIApplication.shared.open(url) }
    }

    // iOS can stop the page to free memory. Start it again from the newest save instead of showing a blank screen.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { loadGame() }
}
