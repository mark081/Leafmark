import SwiftUI
import AppKit

@MainActor
final class ActionItem: NSMenuItem {
    private let block: () -> Void
    init(_ title: String, key: String = "", modifiers: NSEvent.ModifierFlags = [.command],
         symbol: String? = nil, checked: Bool = false, perform: @escaping () -> Void) {
        block = perform
        super.init(title: title, action: #selector(runAction), keyEquivalent: key)
        target = self
        keyEquivalentModifierMask = modifiers
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        if checked { state = .on }
    }
    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }
    @objc private func runAction() { block() }
}

private extension NSToolbarItem.Identifier {
    static let sidebar = Self("sidebar")
    static let back = Self("back")
    static let forward = Self("forward")
    static let file = Self("file")
    static let find = Self("find")
    static let style = Self("style")
    static let more = Self("more")
}

@MainActor
final class ReaderWindow: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSMenuDelegate {
    let reader = Reader()
    private let titleView = NSTextField(labelWithString: "Leafmark")
    private let styleMenu = NSMenu()
    private let actionsMenu = NSMenu()
    private let previous = NSToolbarItem(itemIdentifier: .back)
    private let next = NSToolbarItem(itemIdentifier: .forward)

    init(document: URL) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        super.init(window: window)
        reader.host = self
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.title = "Leafmark"
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.minSize = NSSize(width: 710, height: 480)
        window.tabbingMode = .disallowed
        let bar = NSToolbar(identifier: "Leafmark")
        bar.displayMode = .iconOnly
        bar.allowsUserCustomization = false
        bar.delegate = self
        bar.centeredItemIdentifiers = [.file]
        window.toolbar = bar
        let content = NSHostingView(rootView: ReaderShell(reader: reader))
        content.sizingOptions = []
        window.contentView = content
        let visible = window.screen?.visibleFrame ?? window.frame
        window.setContentSize(NSSize(width: min(1120, visible.width * 0.89), height: min(760, visible.height * 0.84)))
        window.center()
        if let parent = NSApp.keyWindow, parent.windowController is ReaderWindow {
            let top = NSPoint(x: parent.frame.minX + 20, y: parent.frame.maxY - 22)
            window.setFrameTopLeftPoint(top)
            window.setFrame(window.constrainFrameRect(window.frame, to: window.screen), display: false)
        }
        reader.open(document)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func windowWillClose(_ notification: Notification) {
        reader.close()
        (NSApp.delegate as? AppDelegate)?.removeReader(self)
    }

    func refreshTitle() {
        let name = reader.url.lastPathComponent
        window?.title = name
        window?.representedURL = reader.url == Files.welcome ? nil : reader.url
        titleView.stringValue = name
        titleView.toolTip = reader.url == Files.welcome ? "Leafmark Guide" : reader.url.path
        titleView.invalidateIntrinsicContentSize()
        previous.isEnabled = reader.canGoBack
        next.isEnabled = reader.canGoForward
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebar, .space, .back, .forward, .flexibleSpace, .file, .flexibleSpace, .find, .style, .more]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        func configure(_ item: NSToolbarItem, _ label: String, _ symbol: String, _ action: Selector? = nil) -> NSToolbarItem {
            item.label = label
            item.toolTip = label
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            item.autovalidates = false
            item.isEnabled = true
            if let action {
                item.target = self
                item.action = action
            }
            return item
        }

        let item = NSToolbarItem(itemIdentifier: identifier)
        switch identifier {
        case .sidebar: return configure(item, "Toggle Sidebar (⌥⌘S)", "sidebar.left", #selector(toggleSidebar))
        case .back: return configure(previous, "Back (⌘[)", "chevron.left", #selector(back))
        case .forward: return configure(next, "Forward (⌘])", "chevron.right", #selector(forward))
        case .find: return configure(item, "Find (⌘F)", "magnifyingglass", #selector(search))
        case .style, .more:
            let menuItem = NSMenuToolbarItem(itemIdentifier: identifier)
            menuItem.showsIndicator = false
            menuItem.menu = identifier == .style ? styleMenu : actionsMenu
            menuItem.menu.delegate = self
            if identifier == .style { return configure(menuItem, "Reading Appearance", "textformat") }
            return configure(menuItem, "More Actions", "ellipsis.circle")
        case .file:
            let icon = NSImageView(image: NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)!)
            icon.contentTintColor = .secondaryLabelColor
            titleView.font = .systemFont(ofSize: 13, weight: .semibold)
            titleView.lineBreakMode = .byTruncatingMiddle
            titleView.maximumNumberOfLines = 1
            titleView.widthAnchor.constraint(lessThanOrEqualToConstant: 260).isActive = true
            titleView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let stack = NSStackView(views: [icon, titleView])
            stack.spacing = 5
            stack.orientation = .horizontal
            stack.alignment = .centerY
            item.view = stack
            item.label = "Document"
            if #available(macOS 26.0, *) { item.isBordered = false }
            return item
        default: return nil
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if menu === styleMenu {
            menu.addItem(.sectionHeader(title: "Typeface"))
            for (key, name) in [("sans", "Sans Serif"), ("serif", "Serif"), ("mono", "Monospaced")] {
                menu.addItem(ActionItem(name, checked: reader.font == key) { [weak reader] in reader?.font = key })
            }
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: "Appearance"))
            for (key, name) in [("auto", "System"), ("light", "Light"), ("dark", "Dark")] {
                let selected = UserDefaults.standard.string(forKey: "appearance") ?? "auto"
                menu.addItem(ActionItem(name, checked: selected == key) {
                    AppDelegate.setAppearance(key)
                })
            }
        } else {
            menu.addItem(ActionItem("Open File…", key: "o", symbol: "folder") { [weak reader] in reader?.openPanel() })
            if reader.url != Files.welcome {
                menu.addItem(ActionItem("Show in Finder", symbol: "magnifyingglass") { [weak self] in self?.reveal() })
                menu.addItem(ActionItem("Copy File Path", symbol: "doc.on.doc") { [weak reader] in
                    guard let reader else { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(reader.url.path, forType: .string)
                })
            }
            menu.addItem(.separator())
            menu.addItem(ActionItem("Reload", key: "r", symbol: "arrow.clockwise") { [weak reader] in
                guard let reader else { return }
                reader.open(reader.url)
            })
            menu.addItem(ActionItem("Print…", key: "p", symbol: "printer") { [weak reader] in reader?.printPage() })
        }
    }

    @objc func back() { reader.travel(-1) }
    @objc func forward() { reader.travel(1) }
    @objc func search() { reader.showFind() }
    @objc func toggleSidebar() { reader.toggleSidebar() }
    func reveal() { NSWorkspace.shared.activateFileViewerSelecting([reader.url]) }
}
