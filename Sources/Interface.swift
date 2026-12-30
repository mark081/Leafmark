import SwiftUI
import WebKit

private struct Paper: NSViewRepresentable {
    let page: Page
    func makeNSView(context: Context) -> ReadingView { page.view }
    func updateNSView(_ view: ReadingView, context: Context) {}
}

private extension Color {
    static let leaf = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.46, green: 0.84, blue: 0.69, alpha: 1)
            : NSColor(srgbRed: 0.08, green: 0.42, blue: 0.325, alpha: 1)
    })
    static let action = Color(red: 0.10, green: 0.45, blue: 0.355)
}

private struct Highlight: ButtonStyle {
    var selected = false
    var accent = false
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? Color.leaf.opacity(0.115) :
                        Color.primary.opacity(configuration.isPressed ? 0.10 : hover ? 0.055 : 0))
            }
            .foregroundStyle(accent || selected ? Color.leaf : Color.primary.opacity(0.82))
            .onHover { hover = $0 }
    }
}

private struct OpenButton: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.action))
            .shadow(color: Color.black.opacity(0.07), radius: 2, y: 1)
            .brightness(configuration.isPressed ? -0.08 : hover ? 0.04 : 0)
            .onHover { hover = $0 }
    }
}

private struct SectionTitle: View {
    let title: String
    @Binding var expanded: Bool
    var body: some View {
        Button { expanded.toggle() } label: {
            HStack {
                Text(title).font(.system(size: 12, weight: .semibold))
                Spacer()
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 14)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
    }
}

private struct Sidebar: View {
    @ObservedObject var reader: Reader
    @ObservedObject var recent = RecentFiles.shared
    @Environment(\.colorScheme) var scheme
    @State private var showRecent = true
    @State private var showOutline = true
    @State private var dropping = false

    private var visibleFiles: [URL] {
        if reader.url == Files.welcome { return [Files.welcome] + recent.urls.prefix(4) }
        return Array(recent.urls.prefix(5))
    }

    private func fileRow(_ url: URL) -> some View {
        let active = url == reader.url
        return Button { reader.open(url) } label: {
            HStack(spacing: 9) {
                Image(systemName: "doc.text")
                    .font(.system(size: 15))
                    .frame(width: 17)
                Text(url.lastPathComponent)
                    .font(.system(size: 13, weight: active ? .medium : .regular))
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 33)
        }
        .buttonStyle(Highlight(selected: active))
        .help(url == Files.welcome ? "Leafmark Guide" : url.path)
        .contextMenu {
            Button("Open in New Window") { (NSApp.delegate as? AppDelegate)?.newReader(url) }
            if url != Files.welcome {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Divider()
                Button("Clear Recent Files") { recent.clear() }
            }
        }
    }

    private func outlineRow(_ heading: Heading, base: Int) -> some View {
        let selected = heading.id == reader.current
        return Button { reader.page.jump(heading.id) } label: {
            HStack(spacing: 11) {
                Capsule().fill(selected ? Color.leaf : .clear).frame(width: 3, height: 17)
                Text(heading.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                    .padding(.leading, CGFloat(heading.level - base) * 12)
                Spacer(minLength: 0)
            }
            .frame(height: 29)
            .padding(.horizontal, 6)
        }
        .buttonStyle(Highlight(accent: selected))
        .help(heading.title)
        .id(heading.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { reader.openPanel() } label: {
                HStack(spacing: 9) {
                    Image(systemName: "folder").font(.system(size: 15, weight: .medium))
                    Text("Open File…").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text("⌘O").font(.system(size: 12, weight: .medium)).opacity(0.8)
                }
                .padding(.horizontal, 13)
                .frame(height: 37)
            }
            .buttonStyle(OpenButton())
            .padding(.horizontal, 4)
            .padding(.top, 19)
            .padding(.bottom, 18)

            if !visibleFiles.isEmpty {
                SectionTitle(title: "Recent Files", expanded: $showRecent)
                if showRecent {
                    VStack(spacing: 2) {
                        ForEach(visibleFiles, id: \.self) { url in fileRow(url) }
                    }
                    .padding(.top, 3)
                }
                Divider().padding(.horizontal, 9).padding(.vertical, 15)
            }
            SectionTitle(title: "Outline", expanded: $showOutline)
            if showOutline {
                if reader.headings.isEmpty {
                    Text("No headings in this file")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                    Spacer()
                } else {
                    let base = reader.headings.map(\.level).min() ?? 1
                    ScrollViewReader { scroll in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(reader.headings) { heading in
                                    outlineRow(heading, base: base)
                                }
                            }
                            .padding(.bottom, 8)
                        }
                        .padding(.top, 3)
                        .onChange(of: reader.current) { _, index in scroll.scrollTo(index) }
                    }
                }
            } else {
                Spacer()
            }

            Button { reader.open(Files.welcome) } label: {
                HStack(spacing: 7) {
                    Image(systemName: "leaf.fill").foregroundStyle(Color.leaf)
                    Text("Leafmark").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Image(systemName: "questionmark.circle").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .frame(height: 33)
            }
            .buttonStyle(Highlight())
            .help("Open the Leafmark guide")
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 12)
        .frame(width: 232)
        .background(scheme == .dark ? Color(white: 0.155) : Color(red: 0.957, green: 0.964, blue: 0.96))
        .overlay { if dropping { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.leaf, lineWidth: 2) } }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(Files.accepts)
            reader.openFiles(files)
            return !files.isEmpty
        } isTargeted: { dropping = $0 }
    }
}

private struct FindBar: View {
    @ObservedObject var reader: Reader
    @FocusState private var focus: Bool
    var body: some View {
        HStack(spacing: 9) {
            Spacer(minLength: 0)
            if reader.noMatch { Text("No matches").font(.callout).foregroundStyle(.secondary) }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find in document", text: $reader.query)
                    .textFieldStyle(.plain)
                    .focused($focus)
                    .onChange(of: reader.query) { _, _ in reader.find() }
                    .onSubmit { reader.find(backwards: NSApp.currentEvent?.modifierFlags.contains(.shift) == true) }
                if !reader.query.isEmpty {
                    Button { reader.query = ""; focus = true } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .help("Clear search")
                }
            }
            .frame(maxWidth: 265)
            .padding(.vertical, 5).padding(.horizontal, 9)
            .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.65)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(focus ? Color.leaf : .clear))
            Group {
                Button { reader.find(backwards: true) } label: { Image(systemName: "chevron.up") }.help("Previous match")
                Button { reader.find() } label: { Image(systemName: "chevron.down") }.help("Next match")
            }
            .buttonStyle(.borderless)
            .disabled(reader.query.isEmpty)
            Button("Done") { reader.endSearch() }
        }
        .padding(.horizontal, 15)
        .frame(height: 44)
        .onAppear { focus = true }
        .onChange(of: reader.searchFocus) { _, _ in focus = true }
        .onExitCommand { reader.endSearch() }
    }
}

private struct StatusBar: View {
    @ObservedObject var reader: Reader
    private func modeButton(_ name: String, _ symbol: String, source: Bool) -> some View {
        Button {
            if reader.showSource != source { reader.showSource = source }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                Text(name)
            }
            .font(.system(size: 12, weight: reader.showSource == source ? .semibold : .regular))
            .padding(.horizontal, 9)
            .frame(height: 26)
        }
        .buttonStyle(Highlight(selected: reader.showSource == source))
    }

    var body: some View {
        HStack(spacing: 4) {
            modeButton("Preview", "eye", source: false)
            modeButton("Source", "chevron.left.forwardslash.chevron.right", source: true)
            Spacer(minLength: 8)
            ViewThatFits(in: .horizontal) {
                Text("\(reader.words.formatted()) \(reader.words == 1 ? "word" : "words")   ·   \(max(1, (reader.words + 219) / 220)) min read")
                Text("\(reader.words.formatted()) words")
                Color.clear.frame(width: 0, height: 1)
            }
            .font(.system(size: 12)).foregroundStyle(.secondary)
            Divider().frame(height: 16).padding(.horizontal, 8)
            Button { reader.adjustZoom(-10) } label: { Image(systemName: "minus").frame(width: 24, height: 24) }
                .disabled(reader.zoom <= 70).help("Zoom out")
            Button { reader.zoom = 100 } label: {
                Text("\(reader.zoom)%").font(.system(size: 12).monospacedDigit()).frame(width: 42, height: 24)
            }.help("Actual size")
            Button { reader.adjustZoom(10) } label: { Image(systemName: "plus").frame(width: 24, height: 24) }
                .disabled(reader.zoom >= 220).help("Zoom in")
        }
        .font(.system(size: 12, weight: .medium))
        .buttonStyle(Highlight())
        .padding(.horizontal, 14)
        .frame(height: 43)
    }
}

struct ReaderShell: View {
    @ObservedObject var reader: Reader
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            if reader.sidebar {
                Sidebar(reader: reader)
                Divider()
            }
            VStack(spacing: 0) {
                if reader.searching {
                    FindBar(reader: reader)
                    Divider()
                }
                if let notice = reader.notice {
                    HStack {
                        Image(systemName: "exclamationmark.triangle")
                        Text(notice).lineLimit(3)
                        Spacer()
                        Button("Dismiss") { reader.notice = nil }
                    }
                    .padding(10).background(Color.orange.opacity(0.09))
                }
                Paper(page: reader.page).frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                StatusBar(reader: reader)
            }
            .background(scheme == .dark ? Color(red: 0.118, green: 0.125, blue: 0.122) : Color.white)
        }
        .tint(Color.leaf)
    }
}
