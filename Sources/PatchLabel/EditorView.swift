import LabelCore
import SwiftUI

struct EditorView: View {
    @ObservedObject var store: ProjectStore

    var body: some View {
        VStack(spacing: 0) {
            TopBar(store: store)
            HStack(spacing: 0) {
                Sidebar(store: store).frame(width: 250)
                Theme.line.frame(width: 1)
                if let p = store.active {
                    PanelEditor(store: store, panel: p)
                    Theme.line.frame(width: 1)
                    Inspector(store: store, panel: p).frame(width: 316)
                } else { EmptyProject(store: store) }
            }
        }
        .background(Theme.chrome)
        .foregroundStyle(.white)
        .tint(Theme.yellow)
        .preferredColorScheme(.dark)
        .sheet(item: $store.sheet) { s in
            switch s {
            case .print: PrintSheet(store: store)
            case .names: if let p = store.active { NamesSheet(store: store, panel: p) }
            }
        }
    }
}

struct AddPanelMenu: View {
    var store: ProjectStore
    var body: some View {
        Menu {
            ForEach(Presets.templates) { t in Button("\(t.name)  –  \(t.detail)") { store.addPanel(t) } }
        } label: { Label("Add panel", systemImage: "plus") }
            .menuStyle(.button)
            .buttonStyle(PlateButton())
            .fixedSize()
    }
}

struct TopBar: View {
    @ObservedObject var store: ProjectStore
    var body: some View {
        HStack(spacing: 8) {
            AddPanelMenu(store: store)
            Button { store.sheet = .names } label: { Label("Names", systemImage: "list.number") }
                .help("Edit all connector names, paste a list or fill a series (⌘L)").disabled(store.active == nil)
            Divider().frame(height: 22).padding(.horizontal, 4)
            Button { store.groupSelection() } label: { Label("Group", systemImage: "rectangle.topthird.inset.filled") }
                .help("Give the selected connectors a shared top label (⌘G)").disabled(store.ports.isEmpty)
            Button { store.ungroupSelection() } label: { Label("Ungroup", systemImage: "rectangle.dashed") }
                .help("Remove the shared top label (⇧⌘G)").disabled(!store.canUngroup)
            Divider().frame(height: 22).padding(.horizontal, 4)
            Button { store.copyStyle() } label: { Label("Copy style", systemImage: "eyedropper") }
                .help("Copy the look of the selection, or of the whole panel (⌥⌘C)").disabled(store.active == nil)
            Button { store.pasteStyle() } label: { Label("Paste style", systemImage: "paintbrush.fill") }
                .help("Apply the copied style (⌥⌘V)").disabled(store.active == nil)
            Spacer()
            Button { store.sheet = .print } label: { Label("Print labels", systemImage: "printer.fill") }
                .buttonStyle(PlateButton(kind: .primary))
                .help("Preview, scale check and print (⌘P)").disabled(store.project.panels.isEmpty)
        }
        .buttonStyle(PlateButton())
        .padding(.horizontal, 12).padding(.bottom, 10).padding(.top, 2)
        .background(Theme.chrome)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }
}

struct EmptyProject: View {
    var store: ProjectStore
    var body: some View {
        VStack(spacing: 14) {
            Text("No panels in this project").font(Theme.din(26))
            Text("Pick a size to start with. You can change every measurement.").font(.system(size: 14)).foregroundStyle(Theme.muted)
            LazyVGrid(columns: [GridItem(.fixed(220)), GridItem(.fixed(220))], spacing: 8) {
                ForEach(Presets.templates) { t in
                    Button { store.addPanel(t) } label: {
                        HStack { Text(t.name); Spacer(); Text(t.detail).foregroundStyle(Theme.muted) }
                    }.buttonStyle(PlateButton(wide: true))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas)
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @ObservedObject var store: ProjectStore
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Panels").font(Theme.din(16)).foregroundStyle(Theme.yellow)
                Spacer()
                Text("\(store.project.panels.count)").font(.system(size: 13).monospacedDigit()).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 4)
            List(selection: Binding(get: { store.panelSelection }, set: { store.selectPanels($0) })) {
                ForEach(store.project.panels) { p in
                    SidebarRow(store: store, panel: p).tag(p.id)
                        .listRowSeparator(.hidden)
                }
                .onMove { store.movePanels($0, $1) }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .contextMenu(forSelectionType: UUID.self) { ids in
                if !ids.isEmpty {
                    Button("Copy") { store.selectPanels(ids); store.copyPanels() }
                    Button(store.pasteTitle) { store.selectPanels(ids); store.paste() }.disabled(!store.canPaste)
                    Button("Duplicate") { store.selectPanels(ids); store.duplicatePanels() }
                    Divider()
                    Button("Copy Style") { store.selectPanels(ids); store.copyStyle(ofPanels: true) }
                    Button("Paste Style") { store.selectPanels(ids); store.pasteStyle(ofPanels: true) }.disabled(!store.canPasteStyle)
                    Divider()
                    Button("Delete") { store.selectPanels(ids); store.deletePanels() }
                } else { Button(store.pasteTitle) { store.paste() }.disabled(!store.canPaste) }
            }
            .onDeleteCommand { store.deletePanels() }
            HStack(spacing: 6) {
                Button { store.duplicatePanels() } label: { Label("Duplicate", systemImage: "plus.square.on.square").frame(maxWidth: .infinity) }
                    .help("Duplicate the selected panels (⌘D)")
                Button { store.deletePanels() } label: { Image(systemName: "trash") }
                    .help("Delete the selected panels").accessibilityLabel("Delete panels")
            }
            .buttonStyle(PlateButton())
            .disabled(store.panelSelection.isEmpty)
            .padding(10)
        }
        .background(Theme.side)
    }
}

struct SidebarRow: View {
    @ObservedObject var store: ProjectStore
    var panel: PatchPanel

    /// Enough connectors to fill the thumbnail at a readable height.
    private var range: Range<Int> {
        let mm = 200.0 / 24.0 * panel.heightMM
        return 0..<min(panel.count, max(1, Int((mm / panel.pitchMM).rounded(.up))))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(panel.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 2)
                if panel.copies > 1 { Text("× \(panel.copies)").font(.system(size: 12, weight: .bold)) }
                Button {
                    store.edit(panel.printed ? "Exclude from Print" : "Include in Print") { p in
                        if let i = p.panels.firstIndex(where: { $0.id == panel.id }) { p.panels[i].printed.toggle() }
                    }
                } label: { Image(systemName: panel.printed ? "printer.fill" : "printer").opacity(panel.printed ? 1 : 0.35) }
                    .buttonStyle(.plain)
                    .help(panel.printed ? "Will be printed. Click to leave it out." : "Not printed. Click to include it.")
                    .accessibilityLabel(panel.printed ? "Included in print" : "Left out of print")
            }
            LabelPicture(panel: panel, range: range).frame(height: 24).frame(maxWidth: .infinity)
                .opacity(panel.printed ? 1 : 0.45)
            Text("\(fmt(panel.widthMM)) × \(fmt(panel.heightMM)) mm  ·  \(panel.count) connectors")
                .font(.system(size: 11.5)).opacity(0.8)
        }
        .padding(.vertical, 5)
    }
}

// MARK: - Centre

struct PanelEditor: View {
    @ObservedObject var store: ProjectStore
    var panel: PatchPanel

    private var tooSmall: [Int] { LabelRenderer.hardToRead(panel) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    TextField("Panel name", text: Binding(get: { panel.name }, set: { v in store.editActive("Rename Panel", key: "panelname") { $0.name = v } }))
                        .textFieldStyle(.plain).font(Theme.din(26))
                        .help("Click to rename the panel")
                    Text("\(fmt(panel.widthMM)) × \(fmt(panel.heightMM)) mm").font(Theme.din(18)).foregroundStyle(Theme.yellow)
                    Text("\(panel.count) × \(fmt(panel.pitchMM)) mm").font(Theme.din(18)).foregroundStyle(Theme.muted)
                        .help("Every connector gets an equal share of the width")
                }
                StripOverview(panel: panel, selected: store.coveredPorts)
            }
            .padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 12)
            .background(Theme.chrome)
            LabelCanvas(store: store).background(Theme.canvas)
            HStack(spacing: 12) {
                if tooSmall.isEmpty {
                    Text(hint).foregroundStyle(Theme.muted)
                } else {
                    Label("Small text on \(tooSmall.count == 1 ? "connector" : "connectors") \(tooSmall.prefix(4).map(panel.numberText).joined(separator: ", "))\(tooSmall.count > 4 ? " …" : ""). Shorten the name or make the label taller.",
                          systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.yellow)
                }
                Spacer()
                Image(systemName: "minus.magnifyingglass").foregroundStyle(Theme.muted)
                Slider(value: $store.zoom, in: 0.5...3).frame(width: 130).accessibilityLabel("Editor size")
                Image(systemName: "plus.magnifyingglass").foregroundStyle(Theme.muted)
            }
            .font(.system(size: 12.5)).lineLimit(1)
            .padding(.horizontal, 16).frame(height: 36)
            .background(Theme.chrome)
        }
        .frame(maxWidth: .infinity)
    }

    private var hint: String {
        if !store.groups.isEmpty { return "Drag the group's ends to resize it. Type to rename." }
        if store.ports.count > 1 { return "Press ⌘G to give these connectors a shared top label." }
        if store.ports.count == 1 { return "Type to rename. Tab goes to the next connector. Drag to select more." }
        return "Click a connector and type its name."
    }
}

/// The whole strip in its true proportions with a millimetre scale.
struct StripOverview: View {
    var panel: PatchPanel
    var selected: Set<Int>
    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width / panel.widthMM, 32 / panel.heightMM)
            let w = panel.widthMM * k, h = panel.heightMM * k
            let y = 38 - h
            ctx.withCGContext { c in
                c.saveGState()
                c.translateBy(x: 0, y: y); c.scaleBy(x: k, y: k)
                LabelRenderer.draw(panel, in: c)
                c.restoreGState()
            }
            for i in selected {
                ctx.fill(Path(CGRect(x: Double(i) * panel.pitchMM * k, y: y - 5, width: panel.pitchMM * k, height: 3)), with: .color(Theme.select))
            }
            let step = [1.0, 5, 10, 20, 50, 100, 200, 500].first { $0 * k >= 34 } ?? 1000
            var t = Path()
            for i in 0...Int((panel.widthMM / step).rounded(.down)) {
                let x = Double(i) * step * k
                t.move(to: CGPoint(x: x, y: 42)); t.addLine(to: CGPoint(x: x, y: 48))
                ctx.draw(Text(fmt(Double(i) * step)).font(.system(size: 10.5).monospacedDigit()).foregroundColor(Theme.muted),
                         at: CGPoint(x: x + 3, y: 50), anchor: UnitPoint(x: 0, y: 0.35))
            }
            t.move(to: CGPoint(x: 0, y: 42)); t.addLine(to: CGPoint(x: w, y: 42))
            t.move(to: CGPoint(x: w, y: 39)); t.addLine(to: CGPoint(x: w, y: 48))
            ctx.stroke(t, with: .color(Theme.muted), lineWidth: 1)
        }
        .frame(height: 58)
        .accessibilityLabel("Whole label, \(fmt(panel.widthMM)) by \(fmt(panel.heightMM)) millimetres")
    }
}
