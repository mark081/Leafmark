import AppKit
import UniformTypeIdentifiers
import WebKit

enum Files {
    static let welcome = Bundle.main.url(forResource: "Welcome", withExtension: "md")!
    static let diagramExtensions = ["mmd", "mermaid"]
    static let extensions = ["md", "markdown", "mdown", "mkd", "mkdn", "mdwn"] + diagramExtensions
    static let openTypes = extensions.compactMap { UTType(filenameExtension: $0) } + [UTType.plainText]

    static func accepts(_ url: URL) -> Bool {
        url.isFileURL && (extensions + ["txt"]).contains(url.pathExtension.lowercased())
    }

    static func localPath(_ href: String, relativeTo directory: URL) -> URL? {
        guard !href.hasPrefix("/"), URLComponents(string: href)?.scheme == nil,
              let part = href.prefix(while: { $0 != "#" && $0 != "?" }).removingPercentEncoding,
              !part.isEmpty, !part.hasPrefix("/"), !part.contains("\0") else { return nil }
        return directory.appendingPathComponent(part).standardizedFileURL
    }

    static func read(_ url: URL) throws -> String {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey])
        guard info.isRegularFile == true else { throw ReadError.notFile }
        let data = try Data(contentsOf: url)
        let utf16 = data.starts(with: [0xFE, 0xFF]) || data.starts(with: [0xFF, 0xFE])
        guard var text = String(data: data, encoding: utf16 ? .utf16 : .utf8),
              !text.contains("\0") else { throw ReadError.encoding }
        if text.first == "\u{feff}" { text.removeFirst() }
        return text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    enum ReadError: LocalizedError {
        case notFile, encoding
        var errorDescription: String? {
            switch self {
            case .notFile: return "Choose a Markdown or Mermaid file to read."
            case .encoding: return "Leafmark can read UTF-8 or UTF-16 text."
            }
        }
    }
}

@MainActor
final class RecentFiles: ObservableObject {
    static let shared = RecentFiles()
    @Published private(set) var urls: [URL] = []
    private let key = "recentDocuments"

    private init() {
        #if !SMOKE_TEST
        urls = (UserDefaults.standard.stringArray(forKey: key) ?? []).map { URL(fileURLWithPath: $0) }
        #endif
    }

    func visit(_ url: URL) {
        guard url != Files.welcome else { return }
        urls = Array(([url] + urls.filter { $0 != url }).prefix(12))
        #if !SMOKE_TEST
        UserDefaults.standard.set(urls.map(\.path), forKey: key)
        NSDocumentController.shared.noteNewRecentDocumentURL(url)
        #endif
    }

    func clear() {
        urls = []
        #if !SMOKE_TEST
        UserDefaults.standard.removeObject(forKey: key)
        NSDocumentController.shared.clearRecentDocuments(nil)
        #endif
    }
}

// WebKit never receives unrestricted file access. The scheme resolves images
// from the active document's folder only, including after symlink resolution.
final class ImageLoader: NSObject, WKURLSchemeHandler {
    var directory = Files.welcome.deletingLastPathComponent()
    var revision = 0

    static func resolve(_ request: URL, directory: URL, revision: Int) -> (URL, String)? {
        let prefix = "leafmark-image://file/\(revision)/"
        let root = directory.resolvingSymlinksInPath().standardizedFileURL
        guard request.absoluteString.hasPrefix(prefix),
              let href = request.absoluteString.dropFirst(prefix.count).removingPercentEncoding,
              let target = Files.localPath(href, relativeTo: root)?.resolvingSymlinksInPath(),
              target.path.hasPrefix(root.path.hasSuffix("/") ? root.path : root.path + "/"),
              let type = UTType(filenameExtension: target.pathExtension),
              type.conforms(to: .image), let mime = type.preferredMIMEType,
              (try? target.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        else { return nil }
        return (target, mime)
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let request = task.request.url,
              let (file, mime) = Self.resolve(request, directory: directory, revision: revision),
              let data = try? Data(contentsOf: file, options: .mappedIfSafe) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        task.didReceive(URLResponse(url: request, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil))
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
