#if SELFTEST
import AppKit
import LabelCore

/// Drives the real window with real events. Only compiled by scripts/ui-test.sh.
@MainActor
enum SelfTest {
    static var fails = 0, passes = 0
    static let out = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PATCHLABEL_OUT"] ?? "/tmp")
    static func check(_ ok: Bool, _ s: String) { if ProcessInfo.processInfo.environment["VERBOSE"] != nil { print(ok ? "ok  " : "BAD ", s); fflush(stdout) }; if ok { passes += 1 } else { fails += 1; print("FAIL: \(s)") } }
    static func wait(_ s: Double = 0.25) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }

    static func snap(_ w: NSWindow, _ name: String) async {
        await wait(0.5)
        guard let v = w.contentView?.superview, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name + ".png"))
    }

    static func find<T: NSView>(_ t: T.Type, in v: NSView?) -> T? {
        guard let v else { return nil }
        if let m = v as? T { return m }
        for s in v.subviews { if let m = find(t, in: s) { return m } }
        return nil
    }

    /// Reports Objective-C exceptions, which AppKit would otherwise swallow.
    static func watchExceptions() {
        typealias Hook = @convention(c) (AnyObject) -> AnyObject
        typealias Setter = @convention(c) (Hook) -> Hook?
        guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "objc_setExceptionPreprocessor") else { return }
        let hook: Hook = { e in
            print("BAD  exception:", (e as? NSException).map { "\($0.name.rawValue): \($0.reason ?? "")" } ?? "?")
            print(Thread.callStackSymbols.prefix(22).joined(separator: "\n")); fflush(stdout)
            MainActor.assumeIsolated { SelfTest.fails += 1 }
            return e
        }
        _ = unsafeBitCast(f, to: Setter.self)(hook)
    }

    static func start() { watchExceptions(); Task { await run(); print("\(passes) UI checks passed, \(fails) failed"); fflush(stdout); exit(fails == 0 ? 0 : 1) } }

    static func run() async {
        await wait(0.5)
        let doc = try! NSDocumentController.shared.openUntitledDocumentAndDisplay(true) as! LabelDocument
        let st = doc.store, w = doc.windowControllers[0].window!, wc = doc.windowControllers[0] as! EditorWindowController
        w.setContentSize(NSSize(width: 1320, height: 800))
        await wait(0.6)
        await snap(w, "1-new")
        check(st.project.panels[0].count == 12 && st.project.panels[0].numbers == .off, "new project: 1U 12x Neutrik D, no numbers")
        // The steps below use a 24-port panel
        st.replace(Project(panels: [Presets.templates.first { $0.count == 24 }!.panel(look: Presets.defaultLook)])); await wait(0.3)
        let cv = find(LabelCanvasView.self, in: w.contentView)!

        func ev(_ t: NSEvent.EventType, _ p: CGPoint, _ clicks: Int = 1, _ m: NSEvent.ModifierFlags = []) {
            w.sendEvent(NSEvent.mouseEvent(with: t, location: cv.convert(p, to: nil), modifierFlags: m, timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!)
        }
        func click(_ t: ProjectStore.EditTarget, _ n: Int = 1, _ m: NSEvent.ModifierFlags = []) async {
            let r = cv.viewRect(t)!
            for i in 1...n { ev(.leftMouseDown, CGPoint(x: r.midX, y: r.midY), i, m); ev(.leftMouseUp, CGPoint(x: r.midX, y: r.midY), i, m) }
            await wait(0.12)
        }
        func key(_ s: String, _ code: UInt16 = 0, _ m: NSEvent.ModifierFlags = []) async {
            w.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: m, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                         context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!)
            await wait(0.06)
        }
        func type(_ s: String) async { for c in s { await key(String(c)) } }
        typealias W = EditorWindowController

        // Typing on a selected connector renames it; Tab moves on
        await click(.port(0))
        check(st.ports == [0], "click selects a connector")
        await type("SRV-1"); await key("\t", 48); await type("SRV-2"); await key("\r", 36)
        await key("\u{1b}", 53)
        check(st.active!.connectors[0].name == "SRV-1" && st.active!.connectors[1].name == "SRV-2", "type, Tab, type: got \(st.active!.connectors.prefix(3).map(\.name))")
        check(cv.field == nil, "Escape ends editing")
        // Escape restores
        await click(.port(0)); await type("zzz"); await key("\u{1b}", 53)
        check(st.active!.connectors[0].name == "SRV-1", "Escape restores the old name")
        // Drag selection
        let a = cv.viewRect(.port(0))!, b = cv.viewRect(.port(3))!
        ev(.leftMouseDown, CGPoint(x: a.midX, y: a.midY)); ev(.leftMouseDragged, CGPoint(x: b.midX, y: b.midY)); ev(.leftMouseUp, CGPoint(x: b.midX, y: b.midY))
        check(st.ports == [0, 1, 2, 3], "drag selects a range")
        check(st.tab == .style, "selecting opens the style tab")
        await snap(w, "2-selected")
        // Group, title typed straight away
        wc.groupSelection(nil); await wait()
        check(cv.field != nil, "grouping starts title editing")
        cv.field?.currentEditor()?.selectAll(nil)
        await type("Servers"); await key("\r", 36)
        check(st.active!.groups.first?.title == "Servers" && st.active!.groups.first?.range == 0..<4, "group titled: \(st.active!.groups)")
        // Resize group by its edge
        let g = st.active!.groups[0], gr = cv.viewRect(.group(g.id))!, c5 = cv.viewRect(.port(5))!
        ev(.leftMouseDown, CGPoint(x: gr.maxX - 2, y: gr.midY)); ev(.leftMouseDragged, CGPoint(x: c5.midX, y: gr.midY)); ev(.leftMouseUp, CGPoint(x: c5.midX, y: gr.midY))
        check(st.active!.groups[0].range == 0..<6, "dragging the edge resizes the group")
        doc.undoManager!.undo(); await wait()
        check(st.active!.groups[0].range == 0..<4, "resize is one undo step")
        doc.undoManager!.redo(); await wait()
        check(st.active!.groups[0].range == 0..<6, "redo works")
        // Copy group + connectors and paste elsewhere
        await click(.group(g.id)); wc.copy(nil)
        await click(.port(6)); wc.paste(nil); await wait()
        check(st.active!.groups.count == 2 && st.active!.connectors[6].name == "SRV-1", "copied group and names paste together")
        // Style copy and paste
        await click(.port(1)); st.applyToElements(Presets.elements[1].style, replacing: true); wc.copyStyle(nil)
        await click(.port(14)); await click(.port(15), 1, .shift); wc.pasteStyle(nil); await wait()
        check(st.active!.connectorStyle(15).fill == st.active!.connectorStyle(1).fill && st.active!.connectors[15].name == "", "style pastes without the name")
        // Paste a spreadsheet column while typing in a cell
        await click(.port(18), 2); await wait()
        check(cv.field != nil, "double click edits")
        check((cv.field?.currentEditor() as? LabelFieldEditor)?.pasteList("X1\nX2\nX3") == true, "column paste is caught"); await wait()
        check(st.active!.connectors[18..<21].map(\.name) == ["X1", "X2", "X3"], "pasted column spreads out: \(st.active!.connectors[18..<22].map(\.name))")
        // Delete clears
        await click(.port(18)); await key("\u{7f}", 51)
        check(st.active!.connectors[18].name == "", "Delete clears a connector")
        await key("", 124, .shift)
        check(st.ports == [18, 19], "Shift+arrow extends")
        await key("", 123, .shift)
        check(st.ports == [18], "Shift+arrow shrinks back: \(st.ports)")
        // Typing in the inspector's own name field
        await click(.port(10)); await wait()
        func fields(_ v: NSView) -> [NSTextField] { (v as? NSTextField).map { [$0] } ?? v.subviews.flatMap(fields) }
        if let f = fields(w.contentView!).filter({ $0.isEditable && $0.convert($0.bounds, to: nil).minX > w.frame.width - 320 }).max(by: { $0.convert($0.bounds, to: nil).minY < $1.convert($1.bounds, to: nil).minY }) {
            w.makeFirstResponder(f); await type("Hall"); await wait()
            check(st.active!.connectors[10].name == "Hall", "inspector name field: \(st.active!.connectors[10].name)")
            let ed = f.currentEditor() as? NSTextView
            check(ed != nil && (ed!.allowsUndo == false || ed!.undoManager !== doc.undoManager), "field typing keeps out of the document undo: \(ed?.allowsUndo ?? true)")
            doc.undoManager!.undo(); await wait()
            check(st.active!.connectors[10].name == "", "typing a name is one undo step")
        } else { check(false, "inspector field found") }
        w.makeFirstResponder(cv)
        // Panels
        st.clearElementSelection(); wc.copy(nil); wc.paste(nil); await wait()
        check(st.project.panels.count == 2 && st.project.panels[1].connectors == st.project.panels[0].connectors, "panel copy and paste")
        wc.duplicatePanels(nil); wc.delete(nil); await wait()
        check(st.project.panels.count == 2, "duplicate and delete")
        wc.selectAll(nil); await wait(); check(st.ports.count == 24, "select all")
        let before = st.project
        st.selectPanels(Set(st.project.panels.map(\.id))); st.applyLook(Presets.looks[1].looks[0].look)
        check(st.project.panels.allSatisfy { $0.look == Presets.looks[1].looks[0].look }, "look applies to all selected panels")
        await wait()
        doc.undoManager!.undo(); check(st.project == before, "undo look")
        // Undo everything returns to the start
        while doc.undoManager!.canUndo { doc.undoManager!.undo() }
        check(st.project.panels.count == 1 && st.active!.connectors.allSatisfy { $0.name.isEmpty }, "undo goes all the way back")

        // Example project and screenshots
        st.replace(Presets.exampleProject()); st.tab = .looks
        await snap(w, "3-example")
        await click(.port(2)); await click(.port(4), 1, .shift); await snap(w, "4-style")
        await click(.group(st.active!.groups[1].id)); await snap(w, "5-group")
        // One group over the whole panel: its title appears once, across the row break
        let example = st.project
        st.editActive("x", key: "wrap") { p in p.addGroup(0..<p.count, title: "One group across all rows") }; await wait()
        check(cv.rows.count > 1, "a wide panel wraps")
        await click(.group(st.active!.groups[0].id)); await snap(w, "11-wrapped")
        await click(.port(0)); await key("", 125); check(st.ports == [cv.rows[1].range.lowerBound], "Down goes to the next row")
        st.replace(example)
        st.clearElementSelection(); st.tab = .panel; await snap(w, "6-panel")
        st.tab = .style; await snap(w, "7-panelstyle")
        w.setContentSize(NSSize(width: 1040, height: 620)); await wait(); await snap(w, "8-small")
        w.setContentSize(NSSize(width: 1320, height: 800))
        st.sheet = .names; await wait(0.8); if let s = w.attachedSheet {
            if let tv = find(NSTextView.self, in: s.contentView) {
                check(tv.string.hasPrefix("Desk 01\nDesk 02"), "names sheet lists names")
                s.makeFirstResponder(tv); tv.insertText("Zed", replacementRange: NSRange(location: 0, length: 7)); await wait()
                tv.undoManager?.undo(); await wait()
                check(tv.undoManager !== doc.undoManager, "names sheet has its own undo")
                check(tv.string.hasPrefix("Desk 01"), "undo typing in the names sheet")
            } else { check(false, "names text view") }
            await snap(s, "9-names")
        } else { check(false, "names sheet") }
        st.sheet = nil; await wait(0.8)
        let printers = NSPrinter.printerNames
        for n in printers { let c = PrinterPapers.choices(for: n); print("\(n): \(c.sizes.count) sizes, custom \(c.custom.map { "\($0.width) x \($0.height)" } ?? "no")"); check(c.sizes.count > 1, "\(n) reports paper sizes") }
        func largest(_ n: String) -> PaperSize { PrinterPapers.choices(for: n).sizes.max { $0.width * $0.height < $1.width * $1.height }! }
        if let big = printers.max(by: { largest($0).width < largest($1).width }) {
            UserDefaults.standard.set(big, forKey: "printer")
            let c = PrinterPapers.choices(for: big)
            st.edit("x") { $0.print.paper = c.isoA.first ?? largest(big); $0.print.margins = PageMargins(top: 40, left: 20, bottom: 10, right: 60) }
            st.sheet = .print; await wait(0.8); if let s = w.attachedSheet { await snap(s, "12-print-large") } else { check(false, "print sheet") }
            st.sheet = nil; await wait(0.8)
            if let strip = c.customSize(600, 300) {
                st.edit("x") { $0.print.paper = strip; $0.print.margins = PageMargins(0) }
                st.sheet = .print; await wait(0.8); if let s = w.attachedSheet { await snap(s, "13-print-custom") }
                st.sheet = nil; await wait(0.8)
            }
            UserDefaults.standard.removeObject(forKey: "printer")
        }
        st.replace(example)
        st.sheet = .print; await wait(0.8); if let s = w.attachedSheet { await snap(s, "10-print") } else { check(false, "print sheet") }
        st.sheet = nil; await wait(0.8)

        // Files
        let u = out.appendingPathComponent("roundtrip.patchlabel")
        try? FileManager.default.removeItem(at: u)
        await withCheckedContinuation { k in
            doc.save(to: u, ofType: "se.patchlabel.project", for: .saveOperation) { e in check(e == nil, "save: \(String(describing: e))"); k.resume() }
        }
        check(!doc.isDocumentEdited, "saved project is clean")
        st.editActive("x", key: "k") { $0.name = "Changed" }; await wait()
        check(doc.isDocumentEdited, "edits mark the project as changed")
        let ty = try? NSDocumentController.shared.typeForContents(of: u)
        check(ty == "se.patchlabel.project", "file type recognised: \(ty ?? "nil")")
        if let d2 = try? LabelDocument(contentsOf: u, ofType: "se.patchlabel.project") { check(d2.store.project == Presets.exampleProject() || d2.store.project.panels.count == 4, "reopen") } else { check(false, "reopen") }

        // Through the real print system, to a file, both orientations, with correction
        for (o, c) in [(PageOrientation.landscape, 1.0), (.portrait, 1.0), (.landscape, 1.02), (.portrait, 0.985)] {
            var p = Presets.exampleProject(); p.print.orientation = o
            let name = NSPrintInfo.shared.printer.name
            Calibration.shared[name] = c
            let v = LabelPrintView(project: p, testPage: false, printer: name)
            let op = v.operation(), f = out.appendingPathComponent("print-\(o.rawValue)-\(c).pdf")
            op.showsPrintPanel = false; op.showsProgressPanel = false
            op.printInfo.jobDisposition = .save
            op.printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = f
            check(op.run(), "print to file \(o)")
            Calibration.shared[name] = 1
        }
        // Every printer's largest sheet, its A4 and a custom size, to a file: the page must come out in exactly that size.
        for (n, name) in printers.enumerated() {
            let c = PrinterPapers.choices(for: name)
            for (k, paper) in [largest(name), c.resolve(.a4), c.customSize(600, 300)].compactMap({ $0 }).enumerated() {
                for o in [PageOrientation.portrait, .landscape] {
                    var p = Presets.exampleProject(); p.print.orientation = o; p.print.paper = paper
                    let op = LabelPrintView(project: p, testPage: false, printer: name).operation()
                    let f = out.appendingPathComponent("paper-\(n)-\(k)-\(o.rawValue).pdf")
                    op.showsPrintPanel = false; op.showsProgressPanel = false
                    op.printInfo.jobDisposition = .save
                    op.printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = f
                    let ok = op.run(), box = CGPDFDocument(f as CFURL)?.page(at: 1)?.getBoxRect(.mediaBox) ?? .zero
                    let w = (o == .landscape ? paper.height : paper.width) * pointsPerMM, h = (o == .landscape ? paper.width : paper.height) * pointsPerMM
                    check(ok && abs(box.width - w) < 1.5 && abs(box.height - h) < 1.5, "\(name) \(paper.title) \(o): file is \(box.size), expected \(w) x \(h)")
                }
            }
        }
        doc.updateChangeCount(.changeCleared)
    }
}
#endif
