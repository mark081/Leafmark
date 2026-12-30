import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private(set) var windows: [ReaderWindow] = []
    private var active: ReaderWindow? { NSApp.mainWindow?.windowController as? ReaderWindow ?? windows.last }
    private var reader: Reader? { active?.reader }
    private let recentMenu = NSMenu(title: "Open Recent")
    private let goMenu = NSMenu(title: "Go")
    private let viewMenu = NSMenu(title: "View")
    private var timer: Timer?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        setupMenus()
        #if !SMOKE_TEST
        Self.applyAppearance(UserDefaults.standard.string(forKey: "appearance") ?? "auto")
        #endif
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if windows.isEmpty { newReader() }
        NSApp.activate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.windows.forEach { $0.reader.reloadIfNeeded() } }
        }
        #if SMOKE_TEST
        Task { await Smoke.run(self.windows[0]) }
        #endif
    }

    func application(_ sender: NSApplication, open urls: [URL]) {
        if let reader { reader.openFiles(urls) }
        else { for url in urls { newReader(url) } }
        active?.showWindow(nil)
        NSApp.activate()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if windows.isEmpty { newReader() }
        return true
    }

    func newReader(_ url: URL = Files.welcome) {
        let controller = ReaderWindow(document: url)
        windows.append(controller)
        controller.showWindow(nil)
        controller.window?.makeFirstResponder(controller.reader.page.view)
    }

    func removeReader(_ controller: ReaderWindow) {
        windows.removeAll { $0 === controller }
    }

    static func setAppearance(_ key: String) {
        UserDefaults.standard.set(key, forKey: "appearance")
        applyAppearance(key)
    }

    static func applyAppearance(_ key: String) {
        switch key {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }

    func openURL(_ url: URL) {
        if let reader { reader.open(url) } else { newReader(url) }
    }

    private func setupMenus() {
        let main = NSMenu()
        func add(_ menu: NSMenu) {
            let entry = NSMenuItem()
            main.addItem(entry)
            entry.submenu = menu
        }
        let app = NSMenu(title: "Leafmark")
        add(app)
        app.addItem(withTitle: "About Leafmark", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        let services = NSMenu(title: "Services")
        app.addItem(withTitle: "Services", action: nil, keyEquivalent: "").submenu = services
        NSApp.servicesMenu = services
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Leafmark", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h").keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Leafmark", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = NSMenu(title: "File")
        add(file)
        file.addItem(ActionItem("New Window", key: "n") { self.newReader() })
        file.addItem(ActionItem("Open…", key: "o") {
            if self.windows.isEmpty { self.newReader() }
            self.reader?.openPanel()
        })
        file.addItem(withTitle: "Open Recent", action: nil, keyEquivalent: "").submenu = recentMenu
        recentMenu.delegate = self
        file.addItem(.separator())
        file.addItem(ActionItem("Reload", key: "r") {
            if let reader = self.reader { reader.open(reader.url) }
        })
        file.addItem(ActionItem("Show in Finder", key: "r", modifiers: [.command, .shift]) { self.active?.reveal() })
        file.addItem(.separator())
        file.addItem(ActionItem("Print…", key: "p") { self.reader?.printPage() })
        file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let edit = NSMenu(title: "Edit")
        add(edit)
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.addItem(ActionItem("Find…", key: "f") { self.reader?.showFind() })
        edit.addItem(ActionItem("Find Next", key: "g") { self.reader?.find() })
        edit.addItem(ActionItem("Find Previous", key: "g", modifiers: [.command, .shift]) { self.reader?.find(backwards: true) })
        add(viewMenu)
        viewMenu.delegate = self
        add(goMenu)
        goMenu.delegate = self
        menuNeedsUpdate(viewMenu)
        menuNeedsUpdate(goMenu)

        let window = NSMenu(title: "Window")
        add(window)
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window
        let help = NSMenu(title: "Help")
        add(help)
        help.addItem(ActionItem("Leafmark Guide") { self.openURL(Files.welcome) })
        NSApp.helpMenu = help
        NSApp.mainMenu = main
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if menu === recentMenu {
            let urls = RecentFiles.shared.urls
            for url in urls {
                let item = ActionItem(url.lastPathComponent) { self.openURL(url) }
                item.toolTip = url.path
                menu.addItem(item)
            }
            if !urls.isEmpty { menu.addItem(.separator()) }
            menu.addItem(ActionItem("Clear Recent Files") { RecentFiles.shared.clear() })
        } else if menu === viewMenu {
            let hide = reader?.sidebar ?? true
            let source = reader?.showSource ?? false
            menu.addItem(ActionItem(hide ? "Hide Sidebar" : "Show Sidebar", key: "s", modifiers: [.command, .option]) { self.reader?.toggleSidebar() })
            menu.addItem(ActionItem(source ? "Show Preview" : "Show Source", key: "m", modifiers: [.command, .shift]) { self.reader?.showSource.toggle() })
            menu.addItem(.separator())
            menu.addItem(ActionItem("Zoom In", key: "+") { self.reader?.adjustZoom(10) })
            let plus = ActionItem("Zoom In", key: "=") { self.reader?.adjustZoom(10) }
            plus.isHidden = true
            plus.allowsKeyEquivalentWhenHidden = true
            menu.addItem(plus)
            menu.addItem(ActionItem("Zoom Out", key: "-") { self.reader?.adjustZoom(-10) })
            menu.addItem(ActionItem("Actual Size", key: "0") { self.reader?.zoom = 100 })
            menu.addItem(.separator())
            menu.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f").keyEquivalentModifierMask = [.command, .control]
        } else if menu === goMenu {
            menu.autoenablesItems = false
            let back = ActionItem("Back", key: "[") { self.reader?.travel(-1) }
            back.isEnabled = reader?.canGoBack == true
            let forward = ActionItem("Forward", key: "]") { self.reader?.travel(1) }
            forward.isEnabled = reader?.canGoForward == true
            menu.addItem(back)
            menu.addItem(forward)
        }
    }
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let appDelegate = AppDelegate()
    application.setActivationPolicy(.regular)
    application.delegate = appDelegate
    withExtendedLifetime(appDelegate) { application.run() }
}
