import AppKit
import LabelCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let recent = NSMenu(title: "Open Recent")

    func applicationWillFinishLaunching(_ n: Notification) { NSApp.mainMenu = buildMenu() }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        #if SELFTEST
        SelfTest.start()
        #endif
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    @objc func newExample(_ s: Any?) {
        guard let doc = try? NSDocumentController.shared.openUntitledDocumentAndDisplay(true) as? LabelDocument else { return }
        doc.store.replace(Presets.exampleProject())
    }

    // MARK: Menu

    private func buildMenu() -> NSMenu {
        let main = NSMenu()
        func menu(_ title: String, _ items: [NSMenuItem]) {
            let i = NSMenuItem(), m = NSMenu(title: title)
            items.forEach(m.addItem)
            i.submenu = m
            main.addItem(i)
        }
        func item(_ t: String, _ a: Selector?, _ k: String = "", _ mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k)
            i.keyEquivalentModifierMask = mods
            i.target = target
            return i
        }
        let line = NSMenuItem.separator
        typealias W = EditorWindowController
        typealias A = NSApplication

        let services = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        services.submenu = NSMenu()
        NSApp.servicesMenu = services.submenu
        menu("PatchLabel", [
            item("About PatchLabel", #selector(A.orderFrontStandardAboutPanel(_:))), line(), services, line(),
            item("Hide PatchLabel", #selector(A.hide(_:)), "h"),
            item("Hide Others", #selector(A.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(A.unhideAllApplications(_:))), line(),
            item("Quit PatchLabel", #selector(A.terminate(_:)), "q"),
        ])

        recent.delegate = self
        let recentItem = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        recentItem.submenu = recent
        menu("File", [
            item("New Project", #selector(NSDocumentController.newDocument(_:)), "n"),
            item("New Example Project", #selector(newExample(_:)), target: self),
            item("Open…", #selector(NSDocumentController.openDocument(_:)), "o"), recentItem, line(),
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
            item("Save…", #selector(NSDocument.save(_:)), "s"),
            item("Duplicate Project", #selector(NSDocument.duplicate(_:)), "S", [.command, .shift]),
            item("Rename…", #selector(NSDocument.rename(_:))),
            item("Move To…", #selector(NSDocument.move(_:))),
            item("Revert to Last Saved", #selector(NSDocument.revertToSaved(_:))), line(),
            item("Export PDF…", #selector(LabelDocument.exportPDF(_:)), "e"),
            item("Print Labels…", #selector(NSDocument.printDocument(_:)), "p"),
        ])

        menu("Edit", [
            item("Undo", Selector(("undo:")), "z"), item("Redo", Selector(("redo:")), "Z", [.command, .shift]), line(),
            item("Cut", #selector(W.cut(_:)), "x"), item("Copy", #selector(W.copy(_:)), "c"),
            item("Paste", #selector(W.paste(_:)), "v"), item("Delete", #selector(W.delete(_:))),
            item("Select All", #selector(W.selectAll(_:)), "a"), line(),
            item("Copy Style", #selector(W.copyStyle(_:)), "c", [.command, .option]),
            item("Paste Style", #selector(W.pasteStyle(_:)), "v", [.command, .option]),
            item("Reset Style", #selector(W.resetStyle(_:)), "r", [.command, .option]),
        ])

        let add = NSMenuItem(title: "New from Size", action: nil, keyEquivalent: "")
        add.submenu = NSMenu()
        for (i, t) in Presets.templates.enumerated() {
            let m = item("\(t.name)  –  \(t.detail)", #selector(W.addTemplate(_:)))
            m.tag = i
            add.submenu!.addItem(m)
        }
        menu("Panel", [
            item("New Panel", #selector(W.addDefaultPanel(_:)), "N", [.command, .shift]), add,
            item("Duplicate Panel", #selector(W.duplicatePanels(_:)), "d"), line(),
            item("Edit All Names…", #selector(W.editNames(_:)), "l"), line(),
            item("Group Connectors", #selector(W.groupSelection(_:)), "g"),
            item("Ungroup", #selector(W.ungroupSelection(_:)), "G", [.command, .shift]),
        ])
        menu("View", [
            item("Larger", #selector(W.zoomIn(_:)), "+"), item("Smaller", #selector(W.zoomOut(_:)), "-"),
            item("Default Size", #selector(W.zoomReset(_:)), "0"), line(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        menu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))), line(),
            item("Bring All to Front", #selector(A.arrangeInFront(_:))),
        ])
        NSApp.windowsMenu = main.items.last?.submenu
        return main
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for u in NSDocumentController.shared.recentDocumentURLs {
            let i = NSMenuItem(title: u.deletingPathExtension().lastPathComponent, action: #selector(openRecent(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = u
            i.toolTip = u.path
            menu.addItem(i)
        }
        if menu.items.isEmpty { menu.addItem(NSMenuItem(title: "No Recent Projects", action: nil, keyEquivalent: "")) }
        else {
            menu.addItem(.separator())
            menu.addItem(NSMenuItem(title: "Clear Menu", action: #selector(NSDocumentController.clearRecentDocuments(_:)), keyEquivalent: ""))
        }
    }

    @objc private func openRecent(_ s: NSMenuItem) {
        guard let u = s.representedObject as? URL else { return }
        NSDocumentController.shared.openDocument(withContentsOf: u, display: true) { _, _, e in
            if let e { NSApp.presentError(e) }
        }
    }
}
