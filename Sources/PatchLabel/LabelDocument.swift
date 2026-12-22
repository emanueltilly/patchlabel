import AppKit
import LabelCore
import SwiftUI
import UniformTypeIdentifiers

@objc(LabelDocument)
final class LabelDocument: NSDocument {
    let store = ProjectStore(Presets.newProject())

    override init() {
        super.init()
        undoManager?.groupsByEvent = false
        store.undo = undoManager
        store.onCoalescedEdit = { [weak self] in self?.updateChangeCount(.changeDone) }
    }

    override class var autosavesInPlace: Bool { true }
    override class func canConcurrentlyReadDocuments(ofType typeName: String) -> Bool { false }

    override func makeWindowControllers() { addWindowController(EditorWindowController(store: store)) }

    override func data(ofType typeName: String) throws -> Data {
        store.breakCoalescing()
        return try store.project.fileData()
    }

    override func read(from data: Data, ofType typeName: String) throws { store.replace(try Project(data: data)) }

    /// ⌘P opens the print sheet with preview and scale check.
    override func printDocument(_ sender: Any?) {
        windowControllers.first?.window?.makeFirstResponder(nil)
        store.sheet = .print
    }

    @objc func exportPDF(_ sender: Any?) { store.sheet = .print }
}

final class EditorWindow: NSWindow {}

/// Single-line fields flatten line breaks, so a column pasted while renaming is caught here
/// and spread over the following connectors instead.
final class LabelFieldEditor: NSTextView {
    override func paste(_ sender: Any?) {
        if let s = NSPasteboard.general.string(forType: .string), pasteList(s) { return }
        super.paste(sender)
    }

    func pasteList(_ s: String) -> Bool {
        guard NamePattern.split(s).count > 1,
              let canvas = (delegate as? NSTextField)?.delegate as? LabelCanvasView else { return false }
        return canvas.pasteList(s)
    }
}

final class EditorWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let store: ProjectStore
    /// Text fields share the document's undo; their own typing undo would tangle with it.
    private lazy var fieldEditor: NSTextView = {
        let t = LabelFieldEditor()
        t.isFieldEditor = true
        t.allowsUndo = false
        t.isRichText = false
        t.isAutomaticDashSubstitutionEnabled = false
        t.isAutomaticQuoteSubstitutionEnabled = false
        t.isAutomaticSpellingCorrectionEnabled = false
        t.isContinuousSpellCheckingEnabled = false
        return t
    }()

    init(store: ProjectStore) {
        self.store = store
        let w = EditorWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 820),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: .darkAqua)
        w.titlebarAppearsTransparent = true
        w.backgroundColor = NSColor(Theme.chrome)
        w.contentMinSize = NSSize(width: 1040, height: 620)
        w.tabbingMode = .automatic
        super.init(window: w)
        let host = NSHostingView(rootView: EditorView(store: store))
        host.sizingOptions = []
        w.contentView = host
        w.delegate = self
        w.center()
        w.setFrameAutosaveName("PatchLabelEditor")
        shouldCascadeWindows = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func windowWillReturnFieldEditor(_ sender: NSWindow, to client: Any?) -> Any? {
        client is NSTextField ? fieldEditor : nil
    }

    // MARK: Commands (reached through the responder chain, so text fields keep their own copy and paste)

    /// True when commands should act on whole panels rather than connectors.
    private var panelsFocused: Bool { !store.hasElementSelection || window?.firstResponder is NSTableView }

    @objc func copy(_ s: Any?) { panelsFocused ? store.copyPanels() : store.copyElements() }
    @objc func cut(_ s: Any?) { copy(s); delete(s) }
    @objc func paste(_ s: Any?) { store.paste() }
    @objc func delete(_ s: Any?) {
        if panelsFocused { store.deletePanels() } else if !store.groups.isEmpty { store.ungroupSelection() } else { store.clearConnectors() }
    }
    @objc override func selectAll(_ s: Any?) {
        if window?.firstResponder is NSTableView { store.selectPanels(Set(store.project.panels.map(\.id))) }
        else if let p = store.active { store.select(ports: Set(0..<p.count), anchor: 0) }
    }
    @objc func copyStyle(_ s: Any?) { store.copyStyle(ofPanels: panelsFocused) }
    @objc func pasteStyle(_ s: Any?) { store.pasteStyle(ofPanels: panelsFocused) }
    @objc func resetStyle(_ s: Any?) { store.resetElementStyles() }
    @objc func duplicatePanels(_ s: Any?) { store.duplicatePanels() }
    @objc func groupSelection(_ s: Any?) { store.groupSelection() }
    @objc func ungroupSelection(_ s: Any?) { store.ungroupSelection() }
    @objc func editNames(_ s: Any?) { store.sheet = .names }
    @objc func addTemplate(_ s: NSMenuItem) { store.addPanel(Presets.templates[s.tag]) }
    @objc func addDefaultPanel(_ s: Any?) { store.addPanel(Presets.templates[0]) }
    @objc func zoomIn(_ s: Any?) { store.zoom = min(store.zoom * 1.25, 3) }
    @objc func zoomOut(_ s: Any?) { store.zoom = max(store.zoom / 1.25, 0.5) }
    @objc func zoomReset(_ s: Any?) { store.zoom = 1 }
    @objc func applyElementPreset(_ s: NSMenuItem) {
        if let p = s.representedObject as? ElementPreset { store.applyToElements(p.style, replacing: true) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if store.sheet != nil { return false }
        let panels = panelsFocused
        let n = panels ? store.panelSelection.count : max(store.ports.count, store.groups.count)
        let noun = panels ? (n == 1 ? "Panel" : "\(n) Panels")
            : store.groups.isEmpty ? (n == 1 ? "Connector" : "\(n) Connectors") : (n == 1 ? "Group" : "\(n) Groups")
        switch item.action {
        case #selector(copy(_:)): item.title = "Copy \(noun)"; return n > 0
        case #selector(cut(_:)): item.title = "Cut \(noun)"; return n > 0
        case #selector(paste(_:)): item.title = store.pasteTitle; return store.canPaste
        case #selector(delete(_:)):
            item.title = panels ? "Delete \(noun)" : store.groups.isEmpty ? "Clear \(noun)" : "Remove \(noun)"
            return n > 0
        case #selector(copyStyle(_:)): return store.active != nil
        case #selector(pasteStyle(_:)): return store.canPasteStyle && store.active != nil
        case #selector(duplicatePanels(_:)): return !store.panelSelection.isEmpty
        case #selector(groupSelection(_:)): return !store.ports.isEmpty
        case #selector(ungroupSelection(_:)): return store.canUngroup
        case #selector(applyElementPreset(_:)): return store.hasElementSelection
        case #selector(editNames(_:)), #selector(resetStyle(_:)), #selector(selectAll(_:)): return store.active != nil
        default: return true
        }
    }
}
