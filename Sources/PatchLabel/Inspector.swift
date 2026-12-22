import LabelCore
import SwiftUI

struct Inspector: View {
    @ObservedObject var store: ProjectStore
    var panel: PatchPanel

    var body: some View {
        VStack(spacing: 0) {
            Picker("Inspector", selection: $store.tab) { ForEach(InspectorTab.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().controlSize(.large)
                .padding(12)
            if store.panelSelection.count > 1, !(store.tab == .style && store.hasElementSelection) {
                Text("Changes apply to \(store.panelSelection.count) selected panels")
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.black)
                    .frame(maxWidth: .infinity).padding(.vertical, 5).background(Theme.yellow)
            }
            Theme.line.frame(height: 1)
            ScrollView {
                VStack(spacing: 0) {
                    switch store.tab {
                    case .panel: PanelTab(store: store, panel: panel)
                    case .looks: LooksTab(store: store, panel: panel)
                    case .style:
                        if store.hasElementSelection, let s = store.elementStyle { ElementTab(store: store, panel: panel, style: s) }
                        else { LookStyleTab(store: store, panel: panel) }
                    }
                }
            }
        }
        .background(Theme.side)
    }
}

// MARK: - Panel

struct PanelTab: View {
    @ObservedObject var store: ProjectStore
    var panel: PatchPanel
    @State private var every = 6

    var body: some View {
        Section2(title: "Size") {
            Row(label: "Label width") {
                NumberBox(value: panel.widthMM, range: PatchPanel.widthLimit, label: "Label width") { v in store.editSelectedPanels("Change Width", key: "w") { $0.widthMM = v } }
            }
            Row(label: "Label height") {
                NumberBox(value: panel.heightMM, range: PatchPanel.heightLimit, step: 0.5, label: "Label height") { v in store.editSelectedPanels("Change Height", key: "h") { $0.heightMM = v } }
            }
            Row(label: "Connectors") {
                NumberBox(value: Double(panel.count), unit: "", range: 1...96, digits: 0, label: "Connectors") { v in store.editSelectedPanels("Change Connectors", key: "n") { $0.setCount(Int(v)) } }
            }
            Row(label: "Each connector") {
                NumberBox(value: panel.pitchMM, range: 1...400, step: 0.5, label: "Width of each connector") { v in
                    store.editSelectedPanels("Change Width", key: "pitch") { $0.widthMM = min(max(v * Double($0.count), 5), 2000) }
                }
            }
            Text("The width is divided equally. Changing “Each connector” sets the label width.")
                .font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        Section2(title: "Numbers") {
            Row(label: "Show") {
                Picker("Numbers", selection: Binding(get: { panel.numbers }, set: { v in store.editSelectedPanels("Change Numbers") { $0.numbers = v } })) {
                    ForEach(NumberPosition.allCases) { Text($0.title).tag($0) }
                }.labelsHidden().fixedSize()
            }
            Row(label: "First number") {
                NumberBox(value: Double(panel.firstNumber), unit: "", range: 0...9999, digits: 0, label: "First number") { v in store.editSelectedPanels("Change Numbers", key: "first") { $0.firstNumber = Int(v) } }
            }
            Row(label: "Leading zero (01)") {
                Toggle("Leading zero", isOn: Binding(get: { panel.padNumbers }, set: { v in store.editSelectedPanels("Change Numbers") { $0.padNumbers = v } })).labelsHidden().toggleStyle(.switch)
            }
        }
        Section2(title: "Groups") {
            Row(label: "Connectors per group") {
                NumberBox(value: Double(every), unit: "", range: 1...48, digits: 0, width: 46, label: "Connectors per group") { every = Int($0) }
            }
            Button("Split into groups of \(every)") {
                store.editSelectedPanels("Split into Groups") { $0.groupEvery(every) { NamePattern.expand("Group {A}", count: $0 + 1).last! } }
            }.buttonStyle(PlateButton(wide: true))
            Button("Remove all groups") { store.editSelectedPanels("Remove Groups") { $0.removeGroups(Set($0.groups.map(\.id))) } }
                .buttonStyle(PlateButton(wide: true)).disabled(panel.groups.isEmpty)
        }
        Section2(title: "Printing") {
            Row(label: "Include when printing") {
                Toggle("Include when printing", isOn: Binding(get: { panel.printed }, set: { v in store.editSelectedPanels("Change Printing") { $0.printed = v } })).labelsHidden().toggleStyle(.switch)
            }
            Row(label: "Copies") {
                NumberBox(value: Double(panel.copies), unit: "", range: 1...99, digits: 0, label: "Copies") { v in store.editSelectedPanels("Change Copies", key: "copies") { $0.copies = Int(v) } }
            }
        }
    }
}

// MARK: - Looks

private func samplePanel(_ look: PanelLook) -> PatchPanel {
    var p = PatchPanel(name: "", widthMM: 54, heightMM: 15, count: 4, look: look)
    p.setNames(["SRV-01", "SRV-02", "AP 1", "AP 2"], from: 0)
    p.addGroup(0..<2, title: "Server")
    p.addGroup(2..<4, title: "Wi-Fi")
    return p
}

struct LooksTab: View {
    @ObservedObject var store: ProjectStore
    var panel: PatchPanel
    @ObservedObject private var library = Library.shared
    @State private var naming = false
    @State private var name = ""
    @State private var renaming: String?

    var body: some View {
        Section2(title: "My looks") {
            if library.looks.isEmpty {
                Text("Save this panel's look to reuse it in any project.").font(.system(size: 12.5)).foregroundStyle(Theme.muted)
            } else {
                grid(library.looks, mine: true)
            }
            Button { name = "\(panel.name) look"; renaming = nil; naming = true } label: { Label("Save current look", systemImage: "plus") }
                .buttonStyle(PlateButton(wide: true))
        }
        .alert(renaming == nil ? "Save look" : "Rename look", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Save") {
                let n = name.trimmingCharacters(in: .whitespaces).isEmpty ? "My look" : name
                if let id = renaming { library.rename(id, n) } else { library.addLook(n, panel.look) }
            }
            Button("Cancel", role: .cancel) {}
        }
        ForEach(Presets.looks) { s in Section2(title: s.title) { grid(s.looks, mine: false) } }
    }

    private func grid(_ looks: [LookPreset], mine: Bool) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 10) {
            ForEach(looks) { l in
                Button { store.applyLook(l.look) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        LabelPicture(panel: samplePanel(l.look)).aspectRatio(54.0 / 15, contentMode: .fit)
                        Text(l.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    }
                    .padding(6)
                    .background(l.look == panel.look ? Theme.raised : Theme.chrome, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(l.look == panel.look ? Theme.yellow : Theme.line, lineWidth: l.look == panel.look ? 2 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Look \(l.name)")
                .contextMenu {
                    if mine {
                        Button("Rename…") { name = l.name; renaming = l.id; naming = true }
                        Button("Replace with Current Look") { library.updateLook(l.id, panel.look) }
                        Button("Delete") { library.remove(l.id) }
                    }
                }
            }
        }
    }
}

// MARK: - Style of the selected connectors or groups

struct ElementTab: View {
    @ObservedObject var store: ProjectStore
    var panel: PatchPanel
    var style: BoxStyle
    @ObservedObject private var library = Library.shared
    @State private var naming = false
    @State private var name = ""

    private var title: String {
        if store.groups.count == 1 { return "Group" }
        if store.groups.count > 1 { return "\(store.groups.count) groups" }
        if store.ports.count == 1, let i = store.ports.first { return "Connector \(panel.numberText(i))" }
        return "\(store.ports.count) connectors"
    }

    var body: some View {
        Section2(title: title) {
            if store.ports.count == 1, let i = store.ports.first, i < panel.count {
                TextField("Name", text: Binding(get: { panel.connectors[i].name }, set: { store.setName(i, $0) }))
                    .textFieldStyle(.roundedBorder).font(.system(size: 15, weight: .semibold))
            }
            if store.groups.count == 1, let g = panel.groups.first(where: { store.groups.contains($0.id) }) {
                TextField("Group title", text: Binding(get: { g.title }, set: { store.setGroupTitle(g.id, $0) }))
                    .textFieldStyle(.roundedBorder).font(.system(size: 15, weight: .semibold))
            }
            if !store.ports.isEmpty {
                Button { store.groupSelection() } label: { Label("Add shared top label", systemImage: "rectangle.topthird.inset.filled") }
                    .buttonStyle(PlateButton(kind: .primary, wide: true))
            } else {
                Button { store.ungroupSelection() } label: { Label("Remove top label", systemImage: "rectangle.dashed") }.buttonStyle(PlateButton(wide: true))
            }
        }
        Section2(title: "Quick styles") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(Presets.elements) { chip($0, mine: false) }
                ForEach(library.elements) { chip($0, mine: true) }
            }
            Button { name = "My style"; naming = true } label: { Label("Save as quick style", systemImage: "plus") }.buttonStyle(PlateButton(wide: true))
        }
        .alert("Save quick style", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Save") { library.addElement(name.isEmpty ? "My style" : name, full(style)) }
            Button("Cancel", role: .cancel) {}
        }
        StyleEditor(style: style) { store.applyToElements($1, key: $0) }
        Section2(title: "Style") {
            HStack {
                Button("Copy") { store.copyStyle() }
                Button("Paste") { store.pasteStyle() }
                Button("Reset") { store.resetElementStyles() }.help("Follow the panel's look again")
            }.buttonStyle(PlateButton(wide: true))
        }
    }

    private func full(_ s: BoxStyle) -> StyleOverride {
        StyleOverride(fill: s.fill, text: s.text, font: s.font, bold: s.bold, uppercase: s.uppercase, vertical: s.vertical,
                      align: s.align, letterMM: s.letterMM, pattern: s.pattern, patternColor: s.patternColor)
    }

    private func chip(_ e: ElementPreset, mine: Bool) -> some View {
        let s = panel.look.connector.applying(e.style)
        var p = PatchPanel(name: "", widthMM: 24, heightMM: 8.5, count: 1, look: PanelLook(connector: s, header: s, borderMM: 0), numbers: .off)
        p.connectors[0].name = e.name
        return Button { store.applyToElements(e.style, replacing: true) } label: {
            LabelPicture(panel: p).aspectRatio(24 / 8.5, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 4)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(e.name).accessibilityLabel("Quick style \(e.name)")
        .contextMenu { if mine { Button("Delete") { library.remove(e.id) } } }
    }
}

// MARK: - Shared style editor

struct StyleEditor: View {
    var style: BoxStyle
    var apply: (String, StyleOverride) -> Void

    var body: some View {
        Section2(title: "Background") {
            SwatchGrid(selected: style.fill) { apply("fill", .init(fill: $0)) }
            Row(label: "Custom colour") { ColorWell(label: "Background colour", value: style.fill) { apply("fill", .init(fill: $0)) } }
            Row(label: "Pattern") {
                Picker("Pattern", selection: Binding(get: { style.pattern }, set: { apply("pattern", .init(pattern: $0)) })) {
                    ForEach(LabelPattern.allCases) { Text($0.title).tag($0) }
                }.labelsHidden().fixedSize()
            }
            if style.pattern != .none {
                Row(label: "Pattern colour") { ColorWell(label: "Pattern colour", value: style.patternColor) { apply("pc", .init(patternColor: $0)) } }
            }
        }
        Section2(title: "Text") {
            Row(label: "Colour") {
                HStack(spacing: 6) {
                    ForEach([RGB.ink, .white, "#FFD100", "#D8001F", "#0057B8"], id: \.self) { c in
                        Button { apply("text", .init(text: c)) } label: {
                            Circle().fill(c.color).overlay(Circle().strokeBorder(style.text == c ? Theme.yellow : .white.opacity(0.35), lineWidth: style.text == c ? 3 : 1)).frame(width: 22, height: 22)
                        }.buttonStyle(.plain).accessibilityLabel("Text colour \(c.hex)")
                    }
                    ColorWell(label: "Text colour", value: style.text) { apply("text", .init(text: $0)) }
                }
            }
            if style.fill.contrast(with: style.text) < 3 {
                HStack {
                    Label("Hard to read on this background", systemImage: "exclamationmark.triangle.fill").font(.system(size: 12.5)).foregroundStyle(Theme.yellow)
                    Spacer()
                    Button("Fix") { apply("text", .init(text: style.fill.readableText)) }.buttonStyle(PlateButton())
                }
            }
            Row(label: "Font") {
                Picker("Font", selection: Binding(get: { style.font }, set: { apply("font", .init(font: $0)) })) {
                    ForEach(LabelFont.allCases) { Text($0.title).tag($0) }
                }.labelsHidden().frame(maxWidth: 190)
            }
            Row(label: "Letter height") {
                HStack(spacing: 6) {
                    Toggle("Automatic", isOn: Binding(get: { style.letterMM == 0 }, set: { apply("size", .init(letterMM: $0 ? 0 : 2.5)) })).toggleStyle(.checkbox).font(.system(size: 13))
                    if style.letterMM > 0 {
                        NumberBox(value: style.letterMM, range: 0.5...60, step: 0.25, width: 48, label: "Letter height") { apply("size", .init(letterMM: $0)) }
                    }
                }
            }
            HStack(spacing: 6) {
                flag("bold", "Bold", style.bold, enabled: style.font.hasWeights) { .init(bold: $0) }
                flag("textformat", "Capital letters", style.uppercase) { .init(uppercase: $0) }
                flag("arrow.counterclockwise", "Turn text sideways", style.vertical) { .init(vertical: $0) }
                Spacer()
                Picker("Alignment", selection: Binding(get: { style.align }, set: { apply("align", .init(align: $0)) })) {
                    Image(systemName: "text.alignleft").tag(LabelAlign.left).accessibilityLabel("Left")
                    Image(systemName: "text.aligncenter").tag(LabelAlign.center).accessibilityLabel("Centre")
                    Image(systemName: "text.alignright").tag(LabelAlign.right).accessibilityLabel("Right")
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
        }
    }

    private func flag(_ icon: String, _ title: String, _ on: Bool, enabled: Bool = true, _ make: @escaping (Bool) -> StyleOverride) -> some View {
        Button { apply(title, make(!on)) } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).frame(width: 32, height: 26)
                .foregroundStyle(on ? .black : .white)
                .background(on ? Theme.yellow : Theme.raised, in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.35).help(title).accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Style of the whole panel

struct LookStyleTab: View {
    @ObservedObject var store: ProjectStore
    var panel: PatchPanel
    enum Part: String, CaseIterable, Identifiable { case connectors = "Connectors", headers = "Groups", lines = "Lines"; var id: String { rawValue } }
    @State private var part = Part.connectors

    private func pick<T: Hashable>(_ key: String, _ path: WritableKeyPath<PanelLook, T>) -> Binding<T> {
        Binding(get: { panel.look[keyPath: path] }, set: { v in store.editLook(key) { $0[keyPath: path] = v } })
    }
    private func number(_ label: String, _ path: WritableKeyPath<PanelLook, Double>, _ r: ClosedRange<Double>) -> some View {
        Row(label: label) { NumberBox(value: panel.look[keyPath: path], range: r, step: 0.1, width: 52, label: label) { v in store.editLook(label) { $0[keyPath: path] = v } } }
    }

    var body: some View {
        Section2(title: "Whole panel") {
            Picker("Part", selection: $part) { ForEach(Part.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
            Text("Select connectors or groups on the label to style only those.").font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        switch part {
        case .connectors:
            StyleEditor(style: panel.look.connector) { k, o in
                store.editLook("c-" + k) { l in
                    l.connector = l.connector.applying(o)
                    // Picking a background replaces automatic colouring.
                    if o.fill != nil { l.tint = .none; if l.paletteTarget == .connectors { l.paletteTarget = .none } }
                }
            }
            Section2(title: "Text size") {
                Row(label: "Same size everywhere") { Toggle("Same size everywhere", isOn: pick("match", \.matchSizes)).labelsHidden().toggleStyle(.switch) }
            }
        case .headers:
            Section2(title: "Layout") {
                Row(label: "Share of height") {
                    Slider(value: pick("share", \.headerShare), in: 0.2...0.6).frame(width: 130).accessibilityLabel("Group share of height")
                    Text("\(fmt(panel.heightMM * panel.look.headerShare, 1)) mm").font(.system(size: 13).monospacedDigit()).frame(width: 56, alignment: .trailing)
                }
                Row(label: "Place below connectors") { Toggle("Place below connectors", isOn: pick("bottom", \.headerAtBottom)).labelsHidden().toggleStyle(.switch) }
            }
            StyleEditor(style: panel.look.header) { k, o in
                store.editLook("h-" + k) { l in
                    l.header = l.header.applying(o)
                    if o.fill != nil, l.paletteTarget == .groups { l.paletteTarget = .none }
                }
            }
        case .lines:
            Section2(title: "Between connectors") {
                Row(label: "Style") { Picker("Divider", selection: pick("div", \.divider)) { ForEach(DividerKind.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize() }
                number("Thickness", \.dividerMM, 0...2)
                number("Between groups", \.groupDividerMM, 0...3)
                Row(label: "Colour") { ColorWell(label: "Divider colour", value: panel.look.dividerColor) { v in store.editLook("dc") { $0.dividerColor = v } } }
            }
            Section2(title: "Border") {
                number("Border thickness", \.borderMM, 0...3)
                Row(label: "Colour") { ColorWell(label: "Border colour", value: panel.look.borderColor) { v in store.editLook("bc") { $0.borderColor = v } } }
            }
            Section2(title: "Automatic colours") {
                Row(label: "New colour for") {
                    Picker("New colour for", selection: Binding(get: { panel.look.paletteTarget }, set: { v in
                        store.editLook("pt") { if $0.palette.isEmpty { $0.palette = [RGB("#FFD100"), "#0072CE", "#FF6A13", "#00A651", "#E4002B", "#8E3AB5"] }; $0.paletteTarget = v }
                    })) { ForEach(PaletteTarget.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize()
                }
                Row(label: "Group tints connectors") {
                    Picker("Group tints connectors", selection: pick("tint", \.tint)) { ForEach(GroupTint.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize()
                }
                if panel.look.paletteTarget != .none {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(44)), count: 5), alignment: .leading) {
                        ForEach(panel.look.palette.indices, id: \.self) { i in
                            ColorWell(label: "Colour \(i + 1)", value: panel.look.palette[i]) { v in store.editLook("pal\(i)") { if $0.palette.indices.contains(i) { $0.palette[i] = v } } }
                        }
                    }
                    HStack {
                        Button("Add colour") { store.editLook("padd\(panel.look.palette.count)") { $0.palette.append(Presets.swatches[$0.palette.count % Presets.swatches.count]) } }
                        Button("Remove last") { store.editLook("prem\(panel.look.palette.count)") { $0.palette.removeLast() } }.disabled(panel.look.palette.count < 2)
                    }.buttonStyle(PlateButton(wide: true))
                }
            }
        }
        Section2(title: "Individual styles") {
            Button("Reset all to this look") { store.resetElementStyles() }.buttonStyle(PlateButton(wide: true))
        }
    }
}
