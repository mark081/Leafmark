import UniformTypeIdentifiers
import AppKit
import WebKit

@MainActor
enum Smoke {
    struct Failure: Error, CustomStringConvertible {
        var description: String
        init(_ message: String) { description = message }
    }

    static func check(_ condition: Bool, _ label: String) throws {
        guard condition else { throw Failure(label) }
        print("PASS  \(label)")
    }

    static func wait(_ label: String, attempts: Int = 100, _ test: @escaping () async throws -> Bool) async throws {
        for _ in 0..<attempts {
            if try await test() { print("PASS  \(label)"); return }
            try await Task.sleep(for: .milliseconds(70))
        }
        throw Failure("Timeout · " + label)
    }

    static func run(_ controller: ReaderWindow) async {
        do {
            try await verify(controller)
            print("All Leafmark checks passed.")
            NSApp.terminate(nil)
        } catch {
            print("FAIL  \(error) · \(controller.reader.notice ?? "No document error")")
            exit(1)
        }
    }

    static func verify(_ controller: ReaderWindow) async throws {
        let reader = controller.reader
        let view = reader.page.view
        func js(_ script: String) async throws -> Bool {
            try await view.evaluateJavaScript(script) as? Bool == true
        }
        try await wait("Welcome document and outline") { reader.headings.count == 7 && reader.words > 100 }
        try await wait("Bundled image rendered") { try await js("document.querySelector('img')?.naturalWidth > 0") }
        try await wait("Welcome diagram rendered offline", attempts: 250) {
            try await js("!!document.querySelector('.mermaid-diagram svg')")
        }
        try check(try await js("document.querySelectorAll('table').length === 2 && document.querySelectorAll('input:checked').length === 2 && !!document.querySelector('pre code.language-swift')"), "Tables, checked tasks and fenced code")
        let fillsPane = """
            (() => {
                const root = document.documentElement;
                const contentWidth = element => {
                    const style = getComputedStyle(element);
                    return element.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
                };
                const width = contentWidth(document.querySelector('article'));
                const canvas = document.querySelector('.diagram-canvas');
                const available = contentWidth(canvas);
                const chart = canvas.querySelector('svg');
                const nativeWidth = chart.viewBox.baseVal.width;
                const expected = Math.min(nativeWidth, Math.max(available, 0.85 * nativeWidth));
                const box = chart.getBoundingClientRect();
                const centered = Math.abs(box.left + box.width / 2 -
                    (canvas.getBoundingClientRect().left + canvas.clientWidth / 2)) <= 1;
                return root.scrollWidth <= root.clientWidth && width >= root.clientWidth - 49 &&
                    ['h1', 'article > p', 'table', 'article > pre', '.mermaid-diagram'].every(selector =>
                        Math.abs(document.querySelector(selector).getBoundingClientRect().width - width) <= 1) &&
                    Math.abs(box.width - expected) <= 1 &&
                    (expected > available + 1 ? canvas.scrollWidth > canvas.clientWidth : centered);
            })()
            """
        let normalWidth = Int(view.bounds.width)
        reader.sidebar = false
        try await wait("Markdown expands and the diagram stays centered when the sidebar closes") {
            try await js("innerWidth > \(normalWidth) + 100 && " + fillsPane)
        }
        reader.sidebar = true
        try await wait("Markdown and Mermaid fit when the sidebar reopens") {
            try await js("Math.abs(innerWidth - \(normalWidth)) <= 1 && " + fillsPane)
        }
        if let window = controller.window {
            let frame = window.frame
            let sidebarWidth = frame.width - view.bounds.width
            defer { window.setFrame(frame, display: true) }
            for width in [760, 1200] {
                var target = frame
                target.size.width = CGFloat(width)
                window.setFrame(target, display: true)
                let expected = Int((target.width - sidebarWidth).rounded())
                try await wait("Reading pane follows the window to \(width) points with sidebar open") {
                    guard abs(view.bounds.width - CGFloat(expected)) <= 1 else { return false }
                    return try await js("Math.abs(innerWidth - \(expected)) <= 1 && " + fillsPane)
                }
                let sizes = try await view.evaluateJavaScript("""
                    ['article > p', '.mermaid-diagram', '.diagram-canvas svg'].map(selector =>
                        Math.round(document.querySelector(selector).getBoundingClientRect().width))
                    """) as? [Int] ?? []
                print("      Pane \(Int(view.bounds.width.rounded())) pt, paragraph, figure and SVG \(sizes) px")
                if width == 1200 {
                    try check(sizes.count == 3 && sizes[0] > 750 && sizes[1] > 750 && sizes[2] < sizes[1],
                              "Widening restores full-width text and figure without stretching the diagram")
                }
            }
        }
        reader.page.jump(3)
        try await wait("Jump to heading") { try await js("window.scrollY > 50") }
        reader.showSource = true
        try await wait("Source mode contains the complete Markdown") {
            let result = try await view.evaluateJavaScript("document.querySelector('#source').textContent") as? String
            return result == reader.text
        }
        try check(try await js("""
            (() => {
                const source = document.querySelector('#source');
                const style = getComputedStyle(source);
                return source.clientWidth === document.documentElement.clientWidth &&
                    parseFloat(style.paddingLeft) <= 24 && parseFloat(style.paddingRight) <= 24;
            })()
            """), "Source uses the full pane with compact margins")
        reader.showSource = false

        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let dir = root.appendingPathComponent("Notes", isDirectory: true)
        let pictures = dir.appendingPathComponent("my images", isDirectory: true)
        try fm.createDirectory(at: pictures, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let page = dir.appendingPathComponent("Read Me.md")
        let second = dir.appendingPathComponent("Linked Page.markdown")
        let image = Bundle.main.url(forResource: "lake", withExtension: "svg")!
        try fm.copyItem(at: image, to: pictures.appendingPathComponent("lake 1.svg"))
        try fm.copyItem(at: image, to: root.appendingPathComponent("outside.svg"))
        try fm.createSymbolicLink(at: dir.appendingPathComponent("escape.svg"), withDestinationURL: root.appendingPathComponent("outside.svg"))
        try """
        # Café 植物

        **Bold** and ~~removed~~ plus `code`.

        <script>window.unwanted = true</script>

        [Next](Linked%20Page.markdown#second)
        ![Local](my%20images/lake%201.svg)
        ![No access](../outside.svg)
        ![Symlink](escape.svg)
        ![Private](https://example.invalid/test.png)

        ## Duplicate
        ## Duplicate
        """.write(to: page, atomically: true, encoding: .utf8)
        let linked = "# Linked\n\n" + String(repeating: "Paragraph.\n\n", count: 40) + "## Second\n\nMore text"
        try linked.write(to: second, atomically: true, encoding: .utf16)
        let bytes = try Data(contentsOf: page)
        reader.openFiles([page])
        try await wait("UTF-8 file, recent files and document title") {
            reader.headings.first?.title == "Café 植物" && RecentFiles.shared.urls.first == page && controller.window?.title == page.lastPathComponent
        }
        try await wait("Relative images with spaces, blocked traversal and symlinks") {
            try await js("document.querySelector('img')?.naturalWidth > 0 && document.querySelectorAll('.missing').length === 2")
        }
        try check(try await js("!!document.querySelector('strong') && !!document.querySelector('s') && !!document.querySelector('code') && document.querySelectorAll('h2')[1].dataset.anchor === 'duplicate-1'"), "Inline formatting and duplicate heading IDs")
        try check(try await js("!window.unwanted && !document.querySelector('script') && document.querySelectorAll('.load').length === 1 && !document.querySelector('img[src^=https]')"), "Inert HTML and opt-in remote images")
        reader.query = "not-in-document"
        reader.find()
        try await wait("No search matches") { reader.noMatch }
        reader.query = "Café"
        reader.find()
        try await wait("Search hit") { !reader.noMatch }
        reader.endSearch()
        _ = try await view.evaluateJavaScript("document.querySelector('a').click()")
        try await wait("Relative Markdown link with anchor, UTF-16") {
            guard reader.headings.last?.title == "Second", reader.text == linked else { return false }
            return try await js("window.scrollY > 100")
        }
        reader.travel(-1)
        try await wait("Back navigation") { reader.headings.first?.title == "Café 植物" && reader.canGoForward }
        try check(try Data(contentsOf: page) == bytes, "Opening, searching and following links leave file bytes untouched")
        try "# Updated in another app".write(to: page, atomically: true, encoding: .utf8)
        try await wait("External edits refresh automatically") { reader.headings.first?.title == "Updated in another app" }
        reader.travel(1)
        try await wait("Forward navigation") { reader.headings.first?.title == "Linked" }

        let diagrams = dir.appendingPathComponent("Diagrams.md")
        let markdown = """
        # Diagrams

        ```mermaid
        flowchart LR
            A[Draft] --> B[Published]
        ```

        ```mermaid
        flowchart LR
            A[Unclosed
        ```

        ```mermaid
        sequenceDiagram
            Reader->>Server: Fetch
            Server-->>Reader: Reply
        ```

        ```text
        flowchart LR
        A --> B
        ```
        """
        try markdown.write(to: diagrams, atomically: true, encoding: .utf8)
        reader.open(diagrams)
        try await wait("Mermaid flowchart and sequence diagram render around a broken block", attempts: 250) {
            guard reader.headings.first?.title == "Diagrams" else { return false }
            return try await js("""
                (() => {
                    const charts = [...document.querySelectorAll('article .mermaid-diagram svg')];
                    return charts.length === 2 &&
                        charts[0].textContent.includes('Published') && charts[1].textContent.includes('Reply') &&
                        charts.every(svg => svg.getBoundingClientRect().width > 0 && svg.getBoundingClientRect().height > 0);
                })()
                """)
        }
        try await wait("Invalid Mermaid shows an error and preserves the original code") {
            try await js("""
                !!document.querySelector('article .mermaid-error') &&
                [...document.querySelectorAll('article pre code')].some(code =>
                    code.textContent.trim() === 'flowchart LR\\n    A[Unclosed')
                """)
        }
        try check(try await js("document.querySelector('article pre code.language-text')?.textContent.trim() === 'flowchart LR\\nA --> B'"),
                  "Ordinary code fences containing diagram syntax remain code")
        try check(try await js("""
            (() => {
                const figure = document.querySelector('.mermaid-diagram');
                const button = figure.querySelector('[aria-label="Show diagram code"]');
                button.click();
                const visible = !!figure.querySelector('pre:not([hidden]) code') && figure.querySelector('.diagram-canvas').hidden;
                button.click();
                return visible && !!figure.querySelector('.diagram-canvas:not([hidden]) svg');
            })()
            """), "Individual diagram code toggle")
        try check(try await js("""
            (() => {
                document.querySelector('[aria-label="Expand diagram"]').click();
                const dialog = document.querySelector('.diagram-viewer[open]');
                const chart = dialog.querySelector('svg');
                const width = chart.getBoundingClientRect().width;
                dialog.querySelector('[aria-label="Zoom in"]').click();
                const larger = chart.getBoundingClientRect().width;
                dialog.querySelector('[aria-label="Actual size"]').click();
                return Math.abs(width - chart.viewBox.baseVal.width) <= 1 && larger > width &&
                    Math.abs(chart.getBoundingClientRect().width - width) <= 1;
            })()
            """), "Small expanded diagrams start at actual size and reset after zoom")
        _ = try await view.evaluateJavaScript("document.querySelector('[aria-label=\"Close diagram\"]').click()")
        try await wait("Closing the viewer restores the inline diagram") {
            try await js("!document.querySelector('dialog') && document.querySelectorAll('article .mermaid-diagram svg').length === 2")
        }
        try check(try await js("""
            (() => {
                document.querySelectorAll('[aria-label="Expand diagram"]')[1].click();
                const dialog = document.querySelector('dialog[open]');
                const pane = dialog.querySelector('.diagram-pane');
                const style = getComputedStyle(pane);
                const available = pane.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
                const svg = pane.querySelector('svg');
                const fills = () => Math.abs(svg.getBoundingClientRect().width - available) <= 1;
                const initial = Math.abs(svg.getBoundingClientRect().width - svg.viewBox.baseVal.width) <= 1;
                dialog.querySelector('[aria-label="Fit diagram"]').click();
                const fits = svg.getBoundingClientRect().height <= pane.clientHeight &&
                    svg.getBoundingClientRect().width <= available + 1 &&
                    dialog.querySelector('[aria-label="Fit diagram"]').getAttribute('aria-pressed') === 'true';
                dialog.querySelector('[aria-label="Fit width"]').click();
                const restored = fills();
                dialog.close();
                return initial && fits && restored;
            })()
            """), "Expanded diagrams enlarge to fit the pane only on request")
        reader.showSource = true
        try await wait("Mermaid source retains all Markdown fences verbatim") {
            let source = try await view.evaluateJavaScript("document.querySelector('#source:not([hidden])')?.textContent ?? ''")
            return source as? String == markdown
        }
        reader.showSource = false
        try await wait("Diagrams remain available after switching back to preview") {
            try await js("document.querySelectorAll('article:not([hidden]) .mermaid-diagram svg').length === 2")
        }
        try """
        # Updated diagram

        ~~~Mermaid
        graph TD
          A[Changed] --> B[Updated]
          click A "https://example.invalid/"
        ~~~
        """.write(to: diagrams, atomically: true, encoding: .utf8)
        try await wait("A saved change replaces diagrams and clears prior errors") {
            try await js("""
                document.querySelector('.mermaid-diagram svg')?.textContent.includes('Changed') &&
                !document.querySelector('.mermaid-error, .mermaid-diagram svg a, .mermaid-diagram svg image')
                """)
        }

        let gallery = dir.appendingPathComponent("Gallery.md")
        let examples = [
            "classDiagram\nAnimal <|-- Duck",
            "erDiagram\nCUSTOMER ||--o{ ORDER : places",
            "stateDiagram-v2\n[*] --> Ready\nReady --> Done",
            "pie\n  \"Pines\" : 30\n  \"Firs\" : 70",
            "gantt\n  title Schedule\n  section Design\n  Review :a1, 2026-03-01, 3d",
            "mindmap\n  root((Camp))\n    Tent\n    Stove",
            "gitGraph\n  commit\n  commit",
            "flowchart LR\nA --> B --> C --> D --> E --> F --> G --> H"
        ]
        try examples.map { "```mermaid\n\($0)\n```" }.joined(separator: "\n\n")
            .write(to: gallery, atomically: true, encoding: .utf8)
        reader.open(gallery)
        try await wait("Class, ER, state, pie, Gantt, mind map and Git diagrams") {
            try await js("document.querySelectorAll('.mermaid-diagram svg').length === \(examples.count) && !document.querySelector('.mermaid-error')")
        }
        try check(try await js("""
            (() => {
                const canvas = [...document.querySelectorAll('.diagram-canvas')].at(-1);
                const svg = canvas.querySelector('svg');
                const scale = svg.getBoundingClientRect().width / svg.viewBox.baseVal.width;
                const root = document.documentElement;
                canvas.scrollLeft = 100;
                return Math.abs(scale - 0.85) < 0.002 && canvas.scrollLeft > 0 &&
                    ['auto', 'scroll'].includes(getComputedStyle(canvas).overflowX) &&
                    root.scrollWidth <= root.clientWidth;
            })()
            """), "Wide diagrams stop shrinking at 85% and scroll locally without page overflow")

        for ext in ["mmd", "mermaid"] {
            let file = dir.appendingPathComponent("Route.\(ext)")
            let route = "flowchart LR\n  Start --> \(ext)\n"
            try route.write(to: file, atomically: true, encoding: .utf8)
            reader.openFiles([file])
            try await wait("Standalone .\(ext) diagram") {
                guard Files.accepts(file), reader.url == file else { return false }
                return try await js("document.querySelector('.mermaid-diagram svg')?.textContent.includes('\(ext)') === true")
            }
            reader.showSource = true
            try await wait("Standalone .\(ext) source has no added fences") {
                let source = try await view.evaluateJavaScript("document.querySelector('#source:not([hidden])')?.textContent ?? ''")
                return source as? String == route
            }
            reader.showSource = false
        }

        let empty = dir.appendingPathComponent("empty.md")
        try Data().write(to: empty)
        reader.open(empty)
        try await wait("Empty Markdown file and word count") {
            guard reader.words == 0 else { return false }
            return try await js("!!document.querySelector('.empty')")
        }
        try check(try await js("!document.querySelector('article .mermaid-diagram, article .mermaid-error, article svg')"),
                  "Switching files clears previous diagrams and errors")
        let binary = dir.appendingPathComponent("invalid.md")
        try Data([0, 1, 2, 3]).write(to: binary)
        try check((try? Files.read(binary)) == nil, "Binary file rejected")
        try check(Files.accepts(page) && Files.accepts(second) && !Files.accepts(binary.deletingPathExtension().appendingPathExtension("png")), "Supported file extensions")
        let systemType = UTType(filenameExtension: "md")
        print("System Markdown type · \(systemType?.identifier ?? "unknown")")
    }
}
