import AppKit
import LabelCore

extension NSPasteboard.PasteboardType {
    static let panels = Self("se.patchlabel.panels")
    static let connectors = Self("se.patchlabel.connectors")
    static let labelStyle = Self("se.patchlabel.style")
}

enum StyleClip: Codable { case look(PanelLook), element(BoxStyle) }

enum InspectorTab: String, CaseIterable, Identifiable {
    case panel = "Panel", looks = "Looks", style = "Style"
    var id: String { rawValue }
}

enum ActiveSheet: String, Identifiable { case print, names; var id: String { rawValue } }

/// One open project: the data, what is selected, and every edit. All edits are undoable.
final class ProjectStore: ObservableObject {
    @Published private(set) var project: Project
    @Published private(set) var panelSelection: Set<UUID> = []
    @Published private(set) var activeID: UUID?
    /// Selected connectors or groups in the active panel. Only one of them is non-empty.
    @Published private(set) var ports: Set<Int> = []
    @Published private(set) var groups: Set<UUID> = []
    @Published var tab: InspectorTab = .looks
    @Published var sheet: ActiveSheet?
    @Published var zoom = 1.0
    /// Set to ask the canvas to start typing in a group title or connector.
    @Published var editRequest: EditTarget?

    enum EditTarget: Equatable { case port(Int), group(UUID) }

    private(set) var anchor = 0
    weak var undo: UndoManager?
    var onCoalescedEdit: (() -> Void)?
    private var lastKey: String?
    private var lastEdit = Date.distantPast

    init(_ p: Project) {
        project = p
        if let f = p.panels.first { panelSelection = [f.id]; activeID = f.id }
    }

    func replace(_ p: Project) {
        project = p
        lastKey = nil
        ports = []; groups = []
        activeID = p.panels.first?.id
        panelSelection = Set(activeID.map { [$0] } ?? [])
    }

    // MARK: Lookup

    var active: PatchPanel? { project.panels.first { $0.id == activeID } }
    var selectedPanels: [PatchPanel] { project.panels.filter { panelSelection.contains($0.id) } }
    var hasElementSelection: Bool { !ports.isEmpty || !groups.isEmpty }

    // MARK: Editing core

    /// Edits sharing a `key` in quick succession (typing, dragging a colour) become one undo step.
    func edit(_ name: String, key: String? = nil, _ body: (inout Project) -> Void) {
        var p = project
        body(&p)
        guard p != project else { return }
        let now = Date()
        if let key, key == lastKey, now.timeIntervalSince(lastEdit) < 1.5 {
            project = p
            onCoalescedEdit?()
        } else {
            register(name, old: project)
            project = p
        }
        lastKey = key
        lastEdit = now
        fixSelection()
    }

    /// Makes the next edit its own undo step.
    func breakCoalescing() { lastKey = nil }

    private func register(_ name: String, old: Project) {
        guard let undo else { return }
        // Explicit groups: every edit is its own step and marks the document as changed at once.
        let own = !undo.isUndoing && !undo.isRedoing
        if own { undo.beginUndoGrouping() }
        undo.registerUndo(withTarget: self) { s in
            let current = s.project
            s.register(name, old: current)
            s.lastKey = nil
            s.project = old
            s.fixSelection()
        }
        undo.setActionName(name)
        if own { undo.endUndoGrouping() }
    }

    private func fixSelection() {
        let ids = Set(project.panels.map(\.id))
        let sel = panelSelection.intersection(ids)
        if sel != panelSelection { panelSelection = sel }
        if activeID == nil || !sel.contains(activeID!) {
            activeID = project.panels.first { sel.contains($0.id) }?.id ?? project.panels.first?.id
            if let a = activeID, sel.isEmpty { panelSelection = [a] }
            ports = []; groups = []
        }
        guard let p = active else { ports = []; groups = []; return }
        let ps = ports.filter { $0 < p.count }
        if ps != ports { ports = ps }
        let gs = groups.intersection(p.groups.map(\.id))
        if gs != groups { groups = gs }
    }

    func editActive(_ name: String, key: String? = nil, _ body: (inout PatchPanel) -> Void) {
        edit(name, key: key.map { "\($0)-\(activeID?.uuidString ?? "")" }) { p in
            if let i = p.panels.firstIndex(where: { $0.id == activeID }) { body(&p.panels[i]) }
        }
    }

    /// Applies to every panel selected in the sidebar.
    func editSelectedPanels(_ name: String, key: String? = nil, _ body: (inout PatchPanel) -> Void) {
        edit(name, key: key.map { "\($0)-\(activeID?.uuidString ?? "")" }) { p in
            for i in p.panels.indices where panelSelection.contains(p.panels[i].id) { body(&p.panels[i]) }
        }
    }

    // MARK: Selection

    func selectPanels(_ ids: Set<UUID>) {
        guard ids != panelSelection, !ids.isEmpty else { return }
        let added = ids.subtracting(panelSelection)
        let new = project.panels.first { added.contains($0.id) }?.id
            ?? (activeID.map(ids.contains) == true ? activeID : project.panels.first { ids.contains($0.id) }?.id)
        panelSelection = ids
        if new != activeID { activeID = new; ports = []; groups = []; anchor = 0 }
        lastKey = nil
    }

    func select(ports p: Set<Int>, anchor a: Int? = nil) {
        if !hasElementSelection, !p.isEmpty { tab = .style }
        groups = []; ports = p
        if let a { anchor = a } else if let f = p.min(), !p.contains(anchor) { anchor = f }
        lastKey = nil
    }

    func select(groups g: Set<UUID>) {
        if !hasElementSelection, !g.isEmpty { tab = .style }
        ports = []; groups = g
        lastKey = nil
    }

    func clearElementSelection() { ports = []; groups = []; lastKey = nil }

    /// Connectors the current selection covers, including those under selected groups.
    var coveredPorts: Set<Int> {
        guard let p = active else { return [] }
        return ports.union(p.groups.filter { groups.contains($0.id) }.flatMap { Array($0.range) })
    }

    // MARK: Panels

    func addPanel(_ t: Presets.Template) {
        insert([t.panel(look: active?.look ?? Presets.defaultLook)], name: "Add Panel")
    }

    private func insert(_ panels: [PatchPanel], name: String) {
        var ids: [UUID] = []
        edit(name) { p in
            var at = (p.panels.lastIndex { panelSelection.contains($0.id) }).map { $0 + 1 } ?? p.panels.count
            for q in panels {
                let c = q.duplicated(name: p.uniqueName(q.name))
                p.panels.insert(c, at: at)
                ids.append(c.id); at += 1
            }
        }
        panelSelection = Set(ids)
        activeID = ids.first
        ports = []; groups = []
    }

    func duplicatePanels() { insert(selectedPanels, name: "Duplicate Panel") }

    func deletePanels() {
        let idx = project.panels.firstIndex { panelSelection.contains($0.id) } ?? 0
        edit("Delete Panel") { $0.panels.removeAll { panelSelection.contains($0.id) } }
        let next = project.panels.isEmpty ? nil : project.panels[min(idx, project.panels.count - 1)].id
        activeID = next
        panelSelection = Set(next.map { [$0] } ?? [])
    }

    func movePanels(_ from: IndexSet, _ to: Int) {
        edit("Move Panel") { p in
            let moving = from.map { p.panels[$0] }
            let at = to - from.filter { $0 < to }.count
            for i in from.reversed() { p.panels.remove(at: i) }
            p.panels.insert(contentsOf: moving, at: at)
        }
    }

    // MARK: Connectors and groups

    func setName(_ i: Int, _ s: String) {
        // Pasted columns spill over the following connectors.
        let parts = NamePattern.split(s)
        editActive("Rename Connector", key: "name\(i)") { p in p.setNames(parts.count > 1 ? parts : [s], from: i) }
    }

    func setGroupTitle(_ id: UUID, _ s: String) {
        let t = s.replacingOccurrences(of: "\n", with: " ")
        editActive("Rename Group", key: "title\(id)") { $0.updateGroups([id]) { $0.title = t } }
    }

    func groupSelection() {
        guard let lo = ports.min(), let hi = ports.max() else { return NSSound.beep() }
        var id: UUID?
        editActive("Group Connectors") { id = $0.addGroup(lo..<(hi + 1), title: "Group") }
        if let id { select(groups: [id]); editRequest = .group(id) }
    }

    func ungroupSelection() {
        let g = groups, p = ports
        guard canUngroup else { return NSSound.beep() }
        editActive("Ungroup") { q in
            if !g.isEmpty { q.removeGroups(g) } else { q.ungroup(connectors: p) }
        }
    }

    var canUngroup: Bool {
        if !groups.isEmpty { return true }
        guard let p = active else { return false }
        return ports.contains { p.groupIndex(at: $0) != nil }
    }

    func clearConnectors() {
        let s = ports
        editActive("Clear Connectors") { p in for i in s { p.connectors[i] = Connector() } }
    }

    // MARK: Styles

    func applyToElements(_ o: StyleOverride, key: String? = nil, replacing: Bool = false) {
        let ps = ports, gs = groups
        editActive("Change Style", key: key.map { "style-\($0)" }) { p in
            func next(_ old: StyleOverride?) -> StyleOverride? { replacing ? o : (old ?? StyleOverride()).merging(o) }
            for i in ps { p.connectors[i].style = next(p.connectors[i].style) }
            p.updateGroups(gs) { $0.style = next($0.style) }
        }
    }

    func resetElementStyles() {
        let ps = ports, gs = groups
        if hasElementSelection {
            editActive("Reset Style") { p in
                for i in ps { p.connectors[i].style = nil }
                p.updateGroups(gs) { $0.style = nil }
            }
        } else {
            editSelectedPanels("Reset Styles") { p in
                for i in p.connectors.indices { p.connectors[i].style = nil }
                p.updateGroups(Set(p.groups.map(\.id))) { $0.style = nil }
            }
        }
    }

    func applyLook(_ look: PanelLook) { editSelectedPanels("Change Look") { $0.look = look } }

    func editLook(_ key: String, _ body: (inout PanelLook) -> Void) {
        editSelectedPanels("Change Look", key: "look-\(key)") { body(&$0.look) }
    }

    /// Resolved style of the first selected element.
    var elementStyle: BoxStyle? {
        guard let p = active else { return nil }
        if let i = ports.min(), i < p.count { return p.connectorStyle(i) }
        if let gi = p.groups.firstIndex(where: { groups.contains($0.id) }) { return p.headerStyle(gi) }
        return nil
    }

    // MARK: Clipboard

    #if SELFTEST
    private let board = NSPasteboard(name: .init("se.patchlabel.selftest"))
    #else
    private let board = NSPasteboard.general
    #endif

    private func write(_ items: [(NSPasteboard.PasteboardType, Data?)], text: String?) {
        board.clearContents()
        for (t, d) in items { if let d { board.setData(d, forType: t) } }
        if let text { board.setString(text, forType: .string) }
    }

    func copyPanels() {
        let ps = selectedPanels
        guard !ps.isEmpty else { return NSSound.beep() }
        write([(.panels, try? JSONEncoder().encode(ps)), (.labelStyle, try? JSONEncoder().encode(StyleClip.look(ps[0].look)))],
              text: ps.map { $0.connectors.map(\.name).joined(separator: "\t") }.joined(separator: "\n"))
    }

    func copyElements() {
        guard let p = active, hasElementSelection, let style = elementStyle else { return NSSound.beep() }
        let clip = p.copyConnectors(coveredPorts)
        write([(.connectors, try? JSONEncoder().encode(clip)), (.labelStyle, try? JSONEncoder().encode(StyleClip.element(style)))],
              text: clip.items.map(\.name).joined(separator: "\n"))
    }

    func paste() {
        if let d = board.data(forType: .panels), let ps = try? JSONDecoder().decode([PatchPanel].self, from: d) {
            insert(ps, name: "Paste Panel")
        } else if let d = board.data(forType: .connectors), let clip = try? JSONDecoder().decode(ConnectorClip.self, from: d) {
            let at = coveredPorts
            var changed: Set<Int> = []
            editActive("Paste Connectors") { changed = $0.paste(clip, at: at) }
            if !changed.isEmpty { select(ports: changed, anchor: changed.min()) }
        } else if let s = board.string(forType: .string), let p = active {
            let names = NamePattern.split(s)
            let targets = p.pasteTargets(clipCount: names.count, coveredPorts)
            editActive("Paste Names") { q in for (k, t) in targets.enumerated() { q.connectors[t].name = names[k % names.count] } }
            select(ports: Set(targets), anchor: targets.first)
        } else { NSSound.beep() }
    }

    var canPaste: Bool { board.availableType(from: [.panels, .connectors, .string]) != nil }
    var canPasteStyle: Bool { board.availableType(from: [.labelStyle]) != nil }

    var pasteTitle: String {
        switch board.availableType(from: [.panels, .connectors, .string]) {
        case .panels: "Paste Panel"
        case .connectors: "Paste Connectors"
        case .string: "Paste Names"
        default: "Paste"
        }
    }

    func copyStyle(ofPanels: Bool = false) {
        let clip: StyleClip
        if !ofPanels, let s = elementStyle { clip = .element(s) } else if let p = active { clip = .look(p.look) } else { return NSSound.beep() }
        write([(.labelStyle, try? JSONEncoder().encode(clip))], text: nil)
    }

    func pasteStyle(ofPanels: Bool = false) {
        guard let d = board.data(forType: .labelStyle), let clip = try? JSONDecoder().decode(StyleClip.self, from: d) else { return NSSound.beep() }
        switch clip {
        case .look(let l): editSelectedPanels("Paste Style") { $0.look = l }
        case .element(let s):
            guard hasElementSelection, !ofPanels else { return NSSound.beep() }
            let ps = ports, gs = groups
            editActive("Paste Style") { p in
                for i in ps { p.applyResolved(s, toConnector: i) }
                p.applyResolved(s, toGroups: gs)
            }
        }
    }
}
