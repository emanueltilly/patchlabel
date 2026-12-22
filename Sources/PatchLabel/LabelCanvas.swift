import AppKit
import LabelCore
import SwiftUI

/// The visual editor: the strip enlarged and wrapped into rows, drawn by the same renderer as the printout.
struct LabelCanvas: NSViewRepresentable {
    @ObservedObject var store: ProjectStore

    func makeNSView(context: Context) -> NSScrollView {
        let s = NSScrollView()
        s.drawsBackground = false
        s.hasVerticalScroller = true
        s.autohidesScrollers = true
        let v = LabelCanvasView(store: store)
        v.autoresizingMask = [.width]
        s.documentView = v
        s.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(v, selector: #selector(LabelCanvasView.relayout),
                                               name: NSView.frameDidChangeNotification, object: s.contentView)
        return s
    }

    func updateNSView(_ s: NSScrollView, context: Context) { (s.documentView as? LabelCanvasView)?.refresh() }
}

final class LabelCanvasView: NSView, NSTextFieldDelegate, NSMenuItemValidation {
    struct Row { var range: Range<Int>; var origin: CGPoint; var layout: PanelLayout }
    enum Hit: Equatable { case port(Int), group(UUID), edge(UUID, start: Bool) }

    let store: ProjectStore
    private(set) var rows: [Row] = []
    private(set) var scale = 1.0
    private var drag: Hit?
    private var dragBase: Set<Int> = []
    private(set) var field: NSTextField?
    private var editing: ProjectStore.EditTarget?
    private var original = ""

    private let side = 26.0, top = 24.0, rowGap = 30.0

    init(store: ProjectStore) {
        self.store = store
        super.init(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
        setAccessibilityRole(.group)
        setAccessibilityLabel("Label editor. Use arrow keys to move between connectors and Return to rename.")
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func refresh() {
        relayout()
        if let r = store.editRequest {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.store.editRequest == r else { return }
                self.store.editRequest = nil
                self.beginEditing(r)
            }
        }
    }

    // MARK: Layout

    @objc func relayout() {
        let current = rows.map(\.range)
        rows = []
        defer { needsDisplay = true; window?.invalidateCursorRects(for: self) }
        guard let p = store.active, let clip = enclosingScrollView?.contentView else { return }
        let avail = max(clip.bounds.width - side * 2, 200)
        // Fewest rows that keep connectors comfortably large.
        var per = p.count
        for k in 1...p.count {
            per = (p.count + k - 1) / k
            if avail / Double(per) >= 76 * store.zoom || per == 1 { break }
        }
        // Break between groups where possible. Rows stay put during a drag, so nothing moves under the pointer.
        var ranges = PrintLayout.split(p, maxWidth: Double(per) * p.pitchMM) ?? [0..<p.count]
        if drag != nil, current.last?.upperBound == p.count { ranges = current }
        per = ranges.map(\.count).max() ?? per
        scale = min(avail / (Double(per) * p.pitchMM), 190 * store.zoom / p.heightMM, 260 * store.zoom / p.pitchMM)
        let h = p.heightMM * scale
        var y = top
        for r in ranges {
            let x = side + max(0, (avail - Double(per) * p.pitchMM * scale) / 2)
            rows.append(Row(range: r, origin: CGPoint(x: x, y: y), layout: PanelLayout(p, range: r)))
            y += h + rowGap
        }
        let size = NSSize(width: clip.bounds.width, height: max(y, clip.bounds.height))
        if frame.size != size { setFrameSize(size) }
        if let editing, let f = viewRect(editing) { place(field, over: f) }
    }

    private func toView(_ r: CGRect, _ row: Row) -> CGRect {
        CGRect(x: row.origin.x + r.minX * scale, y: row.origin.y + r.minY * scale, width: r.width * scale, height: r.height * scale)
    }

    func viewRect(_ t: ProjectStore.EditTarget) -> CGRect? {
        // A group cut by a row break is edited where its title is: at the middle of the group.
        if case .group(let id) = t, let g = store.active?.groups.first(where: { $0.id == id }),
           let row = rows.first(where: { $0.range.contains(g.start + g.count / 2) }),
           let h = row.layout.headers.first(where: { $0.id == id }) { return toView(h.frame, row) }
        for row in rows {
            switch t {
            case .port(let i):
                if let c = row.layout.cells.first(where: { $0.index == i }) { return toView(c.frame, row) }
            case .group(let id):
                if let h = row.layout.headers.first(where: { $0.id == id }) { return toView(h.frame, row) }
            }
        }
        return nil
    }

    func hit(_ pt: CGPoint, nearest: Bool = false) -> Hit? {
        guard let p = store.active else { return nil }
        let h = p.heightMM * scale
        var best: (Double, Row)?
        for row in rows {
            let r = CGRect(x: row.origin.x, y: row.origin.y, width: row.layout.size.width * scale, height: h)
            if r.contains(pt) || (nearest && best == nil) { best = (0, row); if r.contains(pt) { break } }
            else if nearest, let b = best, abs(pt.y - r.midY) < abs(pt.y - (b.1.origin.y + h / 2)) { best = (0, row) }
        }
        guard let row = best?.1 else { return nil }
        let mm = CGPoint(x: (pt.x - row.origin.x) / scale, y: (pt.y - row.origin.y) / scale)
        if !nearest, let hd = row.layout.headers.first(where: { $0.frame.contains(mm) }) {
            let g = p.groups[hd.groupIndex], grip = 7 / scale
            if mm.x - hd.frame.minX < grip, hd.range.lowerBound == g.start { return .edge(hd.id, start: true) }
            if hd.frame.maxX - mm.x < grip, hd.range.upperBound == g.range.upperBound { return .edge(hd.id, start: false) }
            return .group(hd.id)
        }
        let i = row.range.lowerBound + Int((mm.x / p.pitchMM).rounded(.down))
        return .port(min(max(i, row.range.lowerBound), row.range.upperBound - 1))
    }

    // MARK: Drawing

    override func draw(_ dirty: NSRect) {
        guard let p = store.active, let ctx = NSGraphicsContext.current?.cgContext else { return }
        for row in rows {
            let h = p.heightMM * scale
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 8, color: CGColor(gray: 0, alpha: 0.5))
            ctx.setFillColor(.white)
            ctx.fill(CGRect(origin: row.origin, size: CGSize(width: row.layout.size.width * scale, height: h)))
            ctx.restoreGState()
            ctx.saveGState()
            ctx.translateBy(x: row.origin.x, y: row.origin.y)
            ctx.scaleBy(x: scale, y: scale)
            LabelRenderer.drawWindow(p, row.range, in: ctx)
            ctx.restoreGState()
        }
        for row in rows {
            for c in row.layout.cells where store.ports.contains(c.index) { outline(toView(c.frame, row), ctx) }
            for hd in row.layout.headers where store.groups.contains(hd.id) {
                let r = toView(hd.frame, row)
                outline(r, ctx)
                let g = p.groups[hd.groupIndex]
                // Handles only at the group's real ends, not at a row break.
                for (x, end) in [(r.minX, hd.range.lowerBound == g.start), (r.maxX, hd.range.upperBound == g.range.upperBound)] where end {
                    let k = CGRect(x: x - 4, y: r.midY - 9, width: 8, height: 18)
                    ctx.setFillColor(.white)
                    ctx.addPath(CGPath(roundedRect: k, cornerWidth: 3, cornerHeight: 3, transform: nil)); ctx.fillPath()
                    ctx.setStrokeColor(NSColor(Theme.select).cgColor); ctx.setLineWidth(2)
                    ctx.addPath(CGPath(roundedRect: k, cornerWidth: 3, cornerHeight: 3, transform: nil)); ctx.strokePath()
                }
            }
        }
    }

    private func outline(_ r: CGRect, _ ctx: CGContext) {
        ctx.setStrokeColor(.white)
        ctx.setLineWidth(5)
        ctx.stroke(r.insetBy(dx: 1, dy: 1))
        ctx.setStrokeColor(NSColor(Theme.select).cgColor)
        ctx.setLineWidth(3)
        ctx.stroke(r.insetBy(dx: 1, dy: 1))
    }

    override func resetCursorRects() {
        guard let p = store.active else { return }
        for row in rows {
            for hd in row.layout.headers {
                let r = toView(hd.frame, row), g = p.groups[hd.groupIndex]
                if hd.range.lowerBound == g.start { addCursorRect(CGRect(x: r.minX, y: r.minY, width: 7, height: r.height), cursor: .resizeLeftRight) }
                if hd.range.upperBound == g.range.upperBound { addCursorRect(CGRect(x: r.maxX - 7, y: r.minY, width: 7, height: r.height), cursor: .resizeLeftRight) }
            }
        }
    }

    // MARK: Mouse

    override func mouseDown(with e: NSEvent) {
        endEditing()
        window?.makeFirstResponder(self)
        let h = hit(convert(e.locationInWindow, from: nil))
        drag = nil
        if e.clickCount == 2 {
            switch h {
            case .port(let i): return beginEditing(.port(i))
            case .group(let id), .edge(let id, _): return beginEditing(.group(id))
            case nil: return
            }
        }
        let shift = e.modifierFlags.contains(.shift), cmd = e.modifierFlags.contains(.command)
        switch h {
        case .port(let i):
            if shift, !store.ports.isEmpty { extend(to: i) }
            else if cmd {
                store.select(ports: store.ports.symmetricDifference([i]), anchor: i)
                dragBase = store.ports
            } else { store.select(ports: [i], anchor: i); dragBase = [] }
            drag = h
        case .group(let id):
            store.select(groups: cmd || shift ? store.groups.symmetricDifference([id]) : [id])
        case .edge(let id, _):
            store.select(groups: [id])
            drag = h
        case nil: store.clearElementSelection()
        }
    }

    private func extend(to i: Int) {
        let a = store.anchor
        store.select(ports: Set(min(a, i)...max(a, i)), anchor: a)
    }

    override func mouseDragged(with e: NSEvent) {
        let pt = convert(e.locationInWindow, from: nil)
        guard let drag, let p = store.active, case .port(let i)? = hit(pt, nearest: true) else { return }
        autoscroll(with: e)
        switch drag {
        case .port(let from):
            store.select(ports: dragBase.union(min(from, i)...max(from, i)), anchor: from)
        case .edge(let id, let start):
            guard let g = p.groups.first(where: { $0.id == id }) else { return }
            let r = start ? min(i, g.range.upperBound - 1)..<g.range.upperBound : g.start..<max(i + 1, g.start + 1)
            if r != g.range { store.editActive("Resize Group", key: "resize\(id)") { $0.resizeGroup(id, to: r) } }
        case .group: break
        }
    }

    override func mouseUp(with e: NSEvent) { drag = nil; store.breakCoalescing(); relayout() }

    // MARK: Keyboard

    override func keyDown(with e: NSEvent) {
        guard let p = store.active else { return super.keyDown(with: e) }
        let shift = e.modifierFlags.contains(.shift)
        let cur = store.ports.isEmpty ? store.coveredPorts.min() : (store.anchor == store.ports.min() ? store.ports.max() : store.ports.min())
        func move(_ d: Int) {
            guard let c = cur else { return store.select(ports: [0], anchor: 0) }
            let n = min(max(c + d, 0), p.count - 1)
            shift ? extend(to: n) : store.select(ports: [n], anchor: n)
            if let r = viewRect(.port(n)) { scrollToVisible(r.insetBy(dx: 0, dy: -30)) }
        }
        /// Same column in the row above or below.
        func moveRow(_ d: Int) {
            guard let c = cur, let k = rows.firstIndex(where: { $0.range.contains(c) }) else { return move(0) }
            guard rows.indices.contains(k + d) else { return }
            let to = rows[k + d].range
            move(min(to.lowerBound + c - rows[k].range.lowerBound, to.upperBound - 1) - c)
        }
        switch e.keyCode {
        case 123: move(-1)
        case 124: move(1)
        case 125: moveRow(1)
        case 126: moveRow(-1)
        case 36, 76, 120: // Return, Enter, F2
            if let g = store.groups.first { beginEditing(.group(g)) } else if let c = store.ports.min() { beginEditing(.port(c)) }
        case 48: move(shift ? -1 : 1)
        case 53: store.clearElementSelection()
        case 51, 117:
            if !store.groups.isEmpty { store.ungroupSelection() } else if !store.ports.isEmpty { store.clearConnectors() }
        default:
            // Typing replaces the name straight away, like a spreadsheet.
            if e.modifierFlags.intersection([.command, .control]).isEmpty, let c = e.characters, let u = c.unicodeScalars.first,
               !CharacterSet.controlCharacters.contains(u), !(0xF700...0xF8FF).contains(u.value) {
                if let g = store.groups.first { beginEditing(.group(g), typed: c) }
                else if let i = store.ports.min() { beginEditing(.port(i), typed: c) }
                else { super.keyDown(with: e) }
            } else { super.keyDown(with: e) }
        }
    }

    // MARK: Inline editing

    func beginEditing(_ t: ProjectStore.EditTarget, typed: String? = nil) {
        endEditing()
        relayout()
        guard let p = store.active, let r = viewRect(t) else { return }
        switch t {
        case .port(let i): store.select(ports: [i], anchor: i); original = p.connectors[i].name
        case .group(let id): store.select(groups: [id]); original = p.groups.first { $0.id == id }?.title ?? ""
        }
        let f = NSTextField(string: typed ?? original)
        f.alignment = .center
        f.isBordered = false
        f.drawsBackground = true
        f.backgroundColor = .white
        f.textColor = .black
        f.focusRingType = .none
        f.wantsLayer = true
        f.layer?.borderColor = NSColor(Theme.select).cgColor
        f.layer?.borderWidth = 3
        f.cell?.isScrollable = true
        f.cell?.usesSingleLineMode = true
        f.appearance = NSAppearance(named: .aqua)
        f.delegate = self
        place(f, over: r)
        addSubview(f)
        field = f
        editing = t
        window?.makeFirstResponder(f)
        if typed != nil {
            f.currentEditor()?.selectedRange = NSRange(location: (f.stringValue as NSString).length, length: 0)
            commit(f.stringValue)
        }
        scrollToVisible(r.insetBy(dx: 0, dy: -30))
    }

    private func place(_ f: NSTextField?, over r: CGRect) {
        guard let f else { return }
        let size = min(max(r.height * 0.42, 13), 22)
        f.font = .systemFont(ofSize: size, weight: .bold)
        let h = f.intrinsicContentSize.height + 8, w = max(r.width, 110)
        f.frame = CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
    }

    private func commit(_ s: String) {
        switch editing {
        case .port(let i): store.setName(i, s)
        case .group(let id): store.setGroupTitle(id, s)
        case nil: break
        }
    }

    func controlTextDidChange(_ n: Notification) {
        guard let f = field else { return }
        commit(f.currentEditor()?.string ?? f.stringValue)
    }

    /// Spreads pasted lines from the connector being renamed onwards.
    func pasteList(_ s: String) -> Bool {
        guard case .port(let i)? = editing, let p = store.active else { return false }
        let n = NamePattern.split(s).count
        endEditing()
        store.setName(i, s)
        store.breakCoalescing()
        store.select(ports: Set(i..<min(i + n, p.count)), anchor: i)
        return true
    }

    func controlTextDidEndEditing(_ n: Notification) { if field != nil { endEditing(refocus: false) } }

    func endEditing(refocus: Bool = true) {
        guard let f = field else { return }
        field = nil
        editing = nil
        if refocus { window?.makeFirstResponder(self) }
        f.delegate = nil
        f.removeFromSuperview()
        store.breakCoalescing()
        needsDisplay = true
    }

    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        let step: Int
        switch sel {
        case #selector(insertTab(_:)), #selector(insertNewline(_:)): step = 1
        case #selector(insertBacktab(_:)): step = -1
        case #selector(cancelOperation(_:)):
            commit(original)
            endEditing()
            return true
        default: return false
        }
        let t = editing
        endEditing()
        // Tab and Return walk along the strip.
        if case .port(let i)? = t, let p = store.active, (0..<p.count).contains(i + step) { beginEditing(.port(i + step)) }
        if case .group(let id)? = t, sel != #selector(insertNewline(_:)), let p = store.active,
           let g = p.groups.firstIndex(where: { $0.id == id }), p.groups.indices.contains(g + step) {
            beginEditing(.group(p.groups[g + step].id))
        }
        return true
    }

    // MARK: Context menu

    override func menu(for e: NSEvent) -> NSMenu? {
        endEditing()
        window?.makeFirstResponder(self)
        switch hit(convert(e.locationInWindow, from: nil)) {
        case .port(let i): if !store.ports.contains(i) { store.select(ports: [i], anchor: i) }
        case .group(let id), .edge(let id, _): if !store.groups.contains(id) { store.select(groups: [id]) }
        case nil: store.clearElementSelection()
        }
        typealias W = EditorWindowController
        let m = NSMenu()
        func add(_ t: String, _ a: Selector) { m.addItem(NSMenuItem(title: t, action: a, keyEquivalent: "")) }
        if store.hasElementSelection { add("Rename", #selector(renameSelected(_:))); m.addItem(.separator()) }
        add("Cut", #selector(W.cut(_:))); add("Copy", #selector(W.copy(_:))); add("Paste", #selector(W.paste(_:)))
        add("Clear", #selector(W.delete(_:)))
        m.addItem(.separator())
        add("Copy Style", #selector(W.copyStyle(_:))); add("Paste Style", #selector(W.pasteStyle(_:))); add("Reset Style", #selector(W.resetStyle(_:)))
        let sub = NSMenuItem(title: "Quick Style", action: nil, keyEquivalent: "")
        sub.submenu = NSMenu()
        for p in Presets.elements + Library.shared.elements {
            let i = NSMenuItem(title: p.name, action: #selector(W.applyElementPreset(_:)), keyEquivalent: "")
            i.representedObject = p
            let c = NSColor(cgColor: (p.style.fill ?? .white).cg) ?? .white
            i.image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { r in c.setFill(); r.fill(); return true }
            sub.submenu!.addItem(i)
        }
        m.addItem(sub)
        m.addItem(.separator())
        add("Group Connectors", #selector(W.groupSelection(_:))); add("Ungroup", #selector(W.ungroupSelection(_:)))
        return m
    }

    @objc func renameSelected(_ s: Any?) {
        if let g = store.groups.first { beginEditing(.group(g)) } else if let i = store.ports.min() { beginEditing(.port(i)) }
    }
    func validateMenuItem(_ i: NSMenuItem) -> Bool { true }
}
