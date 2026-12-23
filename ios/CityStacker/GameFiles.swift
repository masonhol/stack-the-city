import UniformTypeIdentifiers
import WebKit

/// Serves the game from inside the app, so it never needs a connection, and hands it the current save.
final class GameFiles: NSObject, WKURLSchemeHandler {
    static let scheme = "citystacker"
    static let start = URL(string: "citystacker://game/index.html")!

    private let saves: SaveStore
    private let root = Bundle.main.resourceURL!.appendingPathComponent("web", isDirectory: true).standardizedFileURL

    init(saves: SaveStore) { self.saves = saves }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        if url.path == "/saves.json" {
            return send(try! JSONEncoder().encode(saves.values), "application/json", url, task)
        }
        let file = root.appendingPathComponent(url.path).standardizedFileURL
        guard file.path.hasPrefix(root.path + "/"), let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let type = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        send(data, type.hasPrefix("text/") ? type + "; charset=utf-8" : type, url, task)
    }

    private func send(_ data: Data, _ type: String, _ url: URL, _ task: WKURLSchemeTask) {
        let headers = ["Content-Type": type, "Content-Length": String(data.count), "Cache-Control": "no-store"]
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
