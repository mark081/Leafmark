import AppKit
import WebKit

struct Heading: Identifiable {
    let id: Int
    let level: Int
    let title: String
}

final class ReadingView: WKWebView {
    var receiveFiles: (([URL]) -> Void)?
    static func files(_ info: NSDraggingInfo) -> [URL] {
        let items = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        return (items ?? []).filter(Files.accepts)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        Self.files(sender).isEmpty ? [] : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingEntered(sender)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        !Self.files(sender).isEmpty
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = Self.files(sender)
        guard !urls.isEmpty else { return false }
        receiveFiles?(urls)
        return true
    }
}

@MainActor
final class Page: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private let images = ImageLoader()
    let view: ReadingView
    weak var reader: Reader?
    private var ready = false

    private static func resource(_ name: String, _ ext: String) -> String {
        try! String(contentsOf: Bundle.main.url(forResource: name, withExtension: ext)!, encoding: .utf8)
    }
    private static let script = ["Vendor/markdown-it.min", "Diagrams", "Reader"]
        .map { resource($0, "js") }.joined(separator: "\n")

    // Inject only the bundled library, and only when a document actually uses it.
    // This leaves the page's script and network policy unchanged.
    private final class MermaidLoader: NSObject, WKScriptMessageHandlerWithReply {
        private static let library = Page.resource("Vendor/mermaid.min", "js")

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                                   replyHandler: @escaping @MainActor (Any?, String?) -> Void) {
            guard message.frameInfo.isMainFrame, let webView = message.webView else {
                replyHandler(nil, "The document is no longer available.")
                return
            }
            webView.evaluateJavaScript(Self.library) { _, error in
                replyHandler(error == nil, error?.localizedDescription)
            }
        }
    }
    private static let html = """
    <!doctype html><html><head><meta charset="utf-8">
    <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src leafmark-image: https:; base-uri 'none'; form-action 'none'">
    <meta name="referrer" content="no-referrer">
    <style>\(resource("Reader", "css"))</style></head>
    <body><article></article><pre id="source" hidden></pre></body></html>
    """

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.setURLSchemeHandler(images, forURLScheme: "leafmark-image")
        let content = config.userContentController
        content.addUserScript(WKUserScript(source: Self.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        content.addScriptMessageHandler(MermaidLoader(), contentWorld: .page, name: "loadMermaid")
        view = ReadingView(frame: .zero, configuration: config)
        super.init()
        content.add(self, name: "reader")
        view.navigationDelegate = self
        view.allowsMagnification = true
        view.registerForDraggedTypes([.fileURL])
        view.receiveFiles = { [weak self] urls in self?.reader?.openFiles(urls) }
        view.loadHTMLString(Self.html, baseURL: nil)
    }

    func close() {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "reader")
        view.stopLoading()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        style()
        render()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        ready = false
        webView.loadHTMLString(Self.html, baseURL: nil)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // External links are only dispatched by a click on a rendered anchor.
        decisionHandler(navigationAction.request.url?.absoluteString == "about:blank" ? .allow : .cancel)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let data = message.body as? [String: Any], let reader else { return }
        if let copy = data["copy"] as? String {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(copy, forType: .string)
            return
        }
        guard data["revision"] as? Int == reader.revision else { return }
        if let items = data["headings"] as? [[String: Any]] {
            reader.headings = items.enumerated().map { i, item in
                Heading(id: i, level: item["level"] as? Int ?? 1, title: item["title"] as? String ?? "")
            }
            reader.words = data["words"] as? Int ?? 0
        }
        if let current = data["current"] as? Int { reader.current = current }
        if let href = data["link"] as? String { reader.follow(href) }
    }

    private func call(_ code: String, _ arguments: [String: Any]) {
        guard ready else { return }
        view.callAsyncJavaScript(code, arguments: arguments, in: nil, in: .page) { [weak self] result in
            if case .failure(let error) = result {
                self?.reader?.notice = "Couldn’t display this document. \(error.localizedDescription)"
            }
        }
    }

    func render(preserving: Bool = false) {
        guard ready, let reader, reader.revision > 0 else { return }
        images.directory = reader.url.deletingLastPathComponent()
        images.revision = reader.revision
        call("window.renderDocument(text, number, preserve, anchor, sourceMode, diagram)", [
            "text": reader.text, "number": reader.revision, "preserve": preserving,
            "anchor": reader.pendingAnchor, "sourceMode": reader.showSource,
            "diagram": Files.diagramExtensions.contains(reader.url.pathExtension.lowercased())
        ])
        reader.pendingAnchor = ""
    }

    func style() {
        guard let reader else { return }
        call("window.setReaderStyle(font, zoom)", ["font": reader.font, "zoom": reader.zoom])
    }

    func jump(_ index: Int) {
        call("window.jumpToHeading(index)", ["index": index])
    }

    func mode() {
        guard let reader else { return }
        call("window.setMode(text, raw)", ["text": reader.text, "raw": reader.showSource])
    }
}
