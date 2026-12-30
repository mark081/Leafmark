import AppKit
import WebKit

@MainActor
final class Reader: ObservableObject {
    weak var host: ReaderWindow?
    let page = Page()
    private(set) var revision = 0
    private(set) var text = ""
    var pendingAnchor = ""
    private var history: [URL] = []
    private var position = -1
    private var lastModified: Date?
    private var loading: Task<Void, Never>?
    private var searchID = 0
    private let settings = UserDefaults.standard

    @Published private(set) var url = Files.welcome
    @Published var words = 0
    @Published var headings: [Heading] = []
    @Published var current = 0
    @Published var notice: String?
    @Published var sidebar = true
    @Published var searching = false
    @Published var query = ""
    @Published var noMatch = false
    @Published var searchFocus = 0
    @Published var showSource = false {
        didSet {
            page.mode()
            if searching { find() }
        }
    }
    @Published var zoom = 100 {
        didSet {
            settings.set(zoom, forKey: "zoom")
            page.style()
        }
    }
    @Published var font = "sans" {
        didSet {
            settings.set(font, forKey: "font")
            page.style()
        }
    }

    init() {
        #if !SMOKE_TEST
        if let number = settings.object(forKey: "zoom") as? Int { zoom = min(220, max(70, number)) }
        font = settings.string(forKey: "font") ?? "sans"
        sidebar = !settings.bool(forKey: "hideSidebar")
        #endif
        page.reader = self
    }

    func close() {
        loading?.cancel()
        page.close()
    }

    var canGoBack: Bool { position > 0 }
    var canGoForward: Bool { position + 1 < history.count }

    func openFiles(_ urls: [URL]) {
        guard let first = urls.first else { return }
        open(first)
        for other in urls.dropFirst() {
            (NSApp.delegate as? AppDelegate)?.newReader(other)
        }
    }

    func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Files.openTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if url != Files.welcome { panel.directoryURL = url.deletingLastPathComponent() }
        guard let window = host?.window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK { self?.openFiles(panel.urls) }
        }
    }

    func open(_ target: URL, position jump: Int? = nil, anchor: String = "", automatic: Bool = false) {
        loading?.cancel()
        let target = target.standardizedFileURL
        let same = target == url && revision != 0
        loading = Task { [weak self] in
            let file = await Task.detached(priority: .userInitiated) { () -> (Date?, Result<String, Error>) in
                let modified = try? target.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                return (modified, Result { try Files.read(target) })
            }.value
            guard let self, !Task.isCancelled else { return }
            self.loading = nil
            switch file.1 {
            case .failure(let error):
                if self.revision == 0 { self.open(Files.welcome) }
                if automatic { self.lastModified = file.0 }
                let message = "Couldn’t open \(target.lastPathComponent). \(error.localizedDescription)"
                if automatic {
                    self.notice = message
                } else if let window = self.host?.window {
                    let alert = NSAlert()
                    alert.messageText = "Couldn’t open \(target.lastPathComponent)"
                    alert.informativeText = error.localizedDescription
                    alert.beginSheetModal(for: window, completionHandler: nil)
                }
            case .success(let content):
                self.notice = nil
                self.lastModified = file.0
                if let jump {
                    self.position = jump
                } else if !same {
                    self.history = Array(self.history.prefix(self.position + 1).suffix(99)) + [target]
                    self.position = self.history.count - 1
                }
                if !same {
                    self.current = 0
                    self.headings = []
                    self.words = 0
                    if self.searching { self.endSearch() }
                }
                self.url = target
                self.text = content
                self.revision += 1
                self.pendingAnchor = anchor
                if !automatic { RecentFiles.shared.visit(target) }
                self.host?.refreshTitle()
                self.page.render(preserving: same)
                if self.searching { self.find() }
            }
        }
    }

    func reloadIfNeeded() {
        guard loading == nil, revision > 0, url != Files.welcome, host?.window?.isVisible == true else { return }
        let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        if modified != lastModified { open(url, automatic: true) }
    }

    func travel(_ offset: Int) {
        let next = position + offset
        guard history.indices.contains(next) else { return }
        open(history[next], position: next)
    }

    func follow(_ href: String) {
        if let external = URL(string: href), ["http", "https", "mailto"].contains(external.scheme?.lowercased()) {
            NSWorkspace.shared.open(external)
        } else if let local = Files.localPath(href, relativeTo: url.deletingLastPathComponent()), Files.accepts(local) {
            let parts = href.split(separator: "#", maxSplits: 1)
            open(local, anchor: parts.count > 1 ? String(parts[1]) : "")
        } else {
            notice = "This link doesn’t point to a supported document, web page, or email address."
        }
    }

    func toggleSidebar() {
        sidebar.toggle()
        settings.set(!sidebar, forKey: "hideSidebar")
    }

    func adjustZoom(_ delta: Int) {
        zoom = min(220, max(70, zoom + delta))
    }

    func showFind() {
        searching = true
        searchFocus += 1
    }

    func find(backwards: Bool = false) {
        searchID += 1
        let request = searchID
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.wraps = true
        page.view.find(query, configuration: config) { [weak self] result in
            guard let self, request == self.searchID else { return }
            self.noMatch = !self.query.isEmpty && !result.matchFound
        }
    }

    func endSearch() {
        searching = false
        query = ""
        find()
        host?.window?.makeFirstResponder(page.view)
    }

    func printPage() {
        guard let window = host?.window else { return }
        let printInfo = NSPrintInfo.shared.copy() as! NSPrintInfo
        printInfo.horizontalPagination = .fit
        printInfo.isVerticallyCentered = false
        printInfo.topMargin = 42
        printInfo.bottomMargin = 42
        printInfo.leftMargin = 42
        printInfo.rightMargin = 42
        let operation = page.view.printOperation(with: printInfo)
        operation.jobTitle = url.deletingPathExtension().lastPathComponent
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }
}
