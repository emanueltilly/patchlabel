import AppKit
import LabelCore
import SwiftUI
import UniformTypeIdentifiers

/// Pages drawn in true size. The project's paper must be one the printer has.
/// Scale correction follows the printer finally chosen in the print dialog.
final class LabelPrintView: NSView {
    let project: Project
    let testPage: Bool
    private let preferred: String
    private var cached: (Double, PrintLayout)?

    init(project: Project, testPage: Bool, printer: String) {
        self.project = project; self.testPage = testPage; preferred = printer
        super.init(frame: .zero)
        setFrameSize(size(layout))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    static func layout(_ p: Project, testPage: Bool, correction c: Double) -> PrintLayout {
        testPage ? .testPage(settings: p.print, correction: c) : PrintLayout(project: p, correction: c)
    }

    var layout: PrintLayout {
        let name = NSPrintOperation.current?.printInfo.printer.name ?? preferred
        let c = Calibration.shared[name.isEmpty ? preferred : name]
        if let cached, cached.0 == c { return cached.1 }
        let l = Self.layout(project, testPage: testPage, correction: c)
        cached = (c, l)
        return l
    }

    private func size(_ l: PrintLayout) -> NSSize {
        NSSize(width: l.paper.width * pointsPerMM, height: l.paper.height * pointsPerMM * Double(max(l.pages.count, 1)))
    }

    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        let l = layout
        setFrameSize(size(l))
        range.pointee = NSRange(location: 1, length: max(l.pages.count, 1))
        return true
    }

    override func rectForPage(_ page: Int) -> NSRect {
        let l = layout, h = l.paper.height * pointsPerMM
        return NSRect(x: 0, y: Double(page - 1) * h, width: l.paper.width * pointsPerMM, height: h)
    }

    override func draw(_ dirty: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let l = layout, h = l.paper.height * pointsPerMM
        for i in l.pages.indices where dirty.intersects(rectForPage(i + 1)) {
            ctx.saveGState()
            ctx.translateBy(x: 0, y: Double(i) * h)
            ctx.scaleBy(x: pointsPerMM, y: pointsPerMM)
            l.draw(page: i, project: project, in: ctx)
            ctx.restoreGState()
        }
    }

    func operation() -> NSPrintOperation {
        let l = layout
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        if let p = NSPrinter(name: preferred) { info.printer = p }
        PrinterPapers.apply(l.settings.paper, landscape: l.landscape, device: preferred, to: info)
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
        info.isHorizontallyCentered = false; info.isVerticallyCentered = false
        info.horizontalPagination = .clip; info.verticalPagination = .clip
        info.scalingFactor = 1
        let op = NSPrintOperation(view: self, printInfo: info)
        op.jobTitle = testPage ? "PatchLabel scale check" : "PatchLabel labels"
        // No scaling, paper or orientation controls: they would spoil the measurements.
        op.printPanel.options = [.showsCopies, .showsPageRange, .showsPreview]
        return op
    }
}

struct PrintSheet: View {
    @ObservedObject var store: ProjectStore
    @ObservedObject private var calibration = Calibration.shared
    @Environment(\.dismiss) private var dismiss
    @AppStorage("printer") private var printer = ""
    @State private var measured = ""
    @State private var message: String?
    @State private var window: NSWindow?

    private var printers: [String] { NSPrinter.printerNames }
    private var device: String {
        if printer == Calibration.pdf || printers.contains(printer) { return printer }
        return NSPrintInfo.shared.printer.name.isEmpty ? (printers.first ?? Calibration.pdf) : NSPrintInfo.shared.printer.name
    }
    private var settings: PrintSettings { store.project.print }
    private var choices: PaperChoices { PrinterPapers.choices(for: device) }
    /// The project with its paper swapped for the selected printer's own version of it. The saved choice is left alone.
    private var project: Project {
        var p = store.project
        p.print.paper = choices.resolve(p.print.paper)
        return p
    }
    private var layout: PrintLayout { PrintLayout(project: project, correction: calibration[device]) }

    private func bind<T>(_ path: WritableKeyPath<PrintSettings, T>) -> Binding<T> {
        Binding(get: { settings[keyPath: path] }, set: { v in store.edit("Change Print Settings", key: "print\(path)") { $0.print[keyPath: path] = v } })
    }

    var body: some View {
        let l = layout
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                pages(l)
                Theme.line.frame(width: 1)
                ScrollView {
                    VStack(spacing: 0) {
                        problems(l)
                        paper(l)
                        margins(l)
                        labels
                        scaleCheck(l.rulerMM)
                        panels
                    }
                }
                .frame(width: 330).background(Theme.side)
            }
            Theme.line.frame(height: 1)
            HStack(spacing: 10) {
                Text(summary(l)).font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("Close") { dismiss() }.buttonStyle(PlateButton()).keyboardShortcut(.cancelAction)
                Button("Export PDF…") { exportPDF() }.buttonStyle(PlateButton()).disabled(l.pages.isEmpty)
                Button { run(testPage: false) } label: { Label("Print", systemImage: "printer.fill") }
                    .buttonStyle(PlateButton(kind: .primary)).keyboardShortcut(.defaultAction)
                    .disabled(l.pages.isEmpty || device == Calibration.pdf)
            }
            .padding(12).background(Theme.chrome)
        }
        .frame(minWidth: 980, idealWidth: 1120, minHeight: 600, idealHeight: 740)
        .foregroundStyle(.white).tint(Theme.yellow).preferredColorScheme(.dark)
        .background(WindowReader(window: $window))
        .onAppear { PrinterPapers.refresh() }
    }

    private func summary(_ l: PrintLayout) -> String {
        if l.pages.isEmpty { return "Nothing to print" }
        return "\(l.labelCount) \(l.labelCount == 1 ? "strip" : "strips") on \(l.pages.count) \(l.pages.count == 1 ? "page" : "pages"), \(l.settings.paper.isCustom ? "\(fmt(l.paper.width, 0)) × \(fmt(l.paper.height, 0)) mm" : "\(l.settings.paper.title) \(l.landscape ? "landscape" : "portrait")")"
    }

    private func pages(_ l: PrintLayout) -> some View {
        ScrollView {
            LazyVStack(spacing: 20) {
                if l.pages.isEmpty {
                    Text("Choose at least one panel to print.").font(.system(size: 15)).foregroundStyle(Theme.muted).padding(.top, 120)
                }
                ForEach(l.pages.indices, id: \.self) { i in
                    Canvas { ctx, size in
                        ctx.withCGContext { c in
                            c.setFillColor(.white); c.fill(CGRect(origin: .zero, size: size))
                            let k = size.width / l.paper.width
                            c.scaleBy(x: k, y: k)
                            l.draw(page: i, project: store.project, in: c)
                            guides(l, 1 / k, c)
                        }
                    }
                    .aspectRatio(l.paper.width / l.paper.height, contentMode: .fit)
                    .frame(maxWidth: l.landscape ? 1000 : 620)
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
                    .accessibilityLabel("Page \(i + 1) preview")
                }
            }
            .padding(24).frame(maxWidth: .infinity)
        }
        .background(Theme.canvas)
    }

    /// On screen only: the margins as a dashed line, and the edges the printer cannot reach in grey.
    private func guides(_ l: PrintLayout, _ px: Double, _ c: CGContext) {
        let page = CGRect(origin: .zero, size: l.paper)
        func inside(_ m: PageMargins) -> CGRect {
            CGRect(x: m.left, y: m.top, width: max(page.width - m.left - m.right, 0), height: max(page.height - m.top - m.bottom, 0))
        }
        c.setFillColor(CGColor(gray: 0, alpha: 0.10))
        c.addRect(page); c.addRect(inside(l.settings.paper.unprintable(landscape: l.landscape))); c.fillPath(using: .evenOdd)
        c.setStrokeColor(CGColor(srgbRed: 0, green: 0.45, blue: 1, alpha: 0.7))
        c.setLineWidth(px); c.setLineDash(phase: 0, lengths: [4 * px, 3 * px])
        c.stroke(inside(l.margins))
    }

    @ViewBuilder private func problems(_ l: PrintLayout) -> some View {
        if !l.problems.isEmpty || !l.splitPanels.isEmpty {
            Section2(title: "Check before printing") {
                ForEach(l.problems) { p in
                    Label(p.message + " It will not be printed.", systemImage: "xmark.octagon.fill").foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
                }
                ForEach(l.splitPanels.sorted(), id: \.self) { i in
                    Label("“\(store.project.panels[i].name)” is wider than the paper. It is divided between connectors, so the parts join edge to edge.", systemImage: "scissors")
                }
            }
            .font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func scaleCheck(_ line: Double) -> some View {
        Section2(title: "Scale check") {
            Text("Every page has a \(fmt(line)) mm line. Measure it with a ruler. If it is not \(fmt(line)) mm, type what you measured.")
                .font(.system(size: 12.5)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                TextField(fmt(line), text: $measured).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                    .font(.system(size: 15, weight: .semibold).monospacedDigit()).frame(width: 80)
                    .accessibilityLabel("Measured length of the \(fmt(line)) mm line").onSubmit { calibrate(line) }
                Text("mm").foregroundStyle(Theme.muted)
                Button("Correct scale") { calibrate(line) }.buttonStyle(PlateButton(wide: true)).disabled(parse(measured) == nil)
            }
            Row(label: "Correction in use") {
                Text("\(String(format: "%.2f", calibration[device] * 100)) %").font(.system(size: 14, weight: .bold).monospacedDigit())
                if calibration[device] != 1 { Button("Reset") { calibration[device] = 1; message = nil }.buttonStyle(PlateButton()) }
            }
            if let message { Text(message).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.yellow).fixedSize(horizontal: false, vertical: true) }
            Button { run(testPage: true) } label: { Label("Print only the scale", systemImage: "ruler") }
                .buttonStyle(PlateButton(wide: true)).disabled(device == Calibration.pdf)
        }
    }

    private func calibrate(_ line: Double) {
        guard let m = parse(measured) else { return }
        guard let c = PrintLayout.correction(current: calibration[device], measuredMM: m, lineMM: line) else {
            message = "\(fmt(m)) mm is too far from \(fmt(line)) mm. Measure in millimetres, and check that the print dialog is set to 100 %."
            return
        }
        calibration[device] = c
        measured = ""
        message = abs(m - line) < 0.005 ? "The scale is correct. Nothing was changed."
            : "Saved for \(device). Print again: the line should now measure \(fmt(line)) mm."
    }

    @ViewBuilder private func paper(_ l: PrintLayout) -> some View {
        let c = choices, now = l.settings.paper
        Section2(title: "Printer and paper") {
            Row(label: "Printer") {
                Picker("Printer", selection: Binding(get: { device }, set: { printer = $0; message = nil })) {
                    ForEach(printers, id: \.self) { Text($0).tag($0) }
                    Divider()
                    Text(Calibration.pdf).tag(Calibration.pdf)
                }.labelsHidden().frame(maxWidth: 240, alignment: .trailing)
            }
            Row(label: "Size") {
                Picker("Paper size", selection: Binding(get: { now.id }, set: { choose($0, now) })) {
                    if !c.isoA.isEmpty { Section("A sizes") { ForEach(c.isoA) { sizeLabel($0) } } }
                    if !c.others.isEmpty { Section("Other sizes") { ForEach(c.others) { sizeLabel($0) } } }
                    if c.custom != nil { Divider(); Text("Custom size…").tag(PaperSize.customID) }
                }.labelsHidden().frame(maxWidth: 240, alignment: .trailing)
            }
            if now.isCustom, let limit = c.custom {
                Row(label: "Width") { NumberBox(value: now.width, range: limit.width, width: 64, label: "Paper width") { setCustom($0, now.height) } }
                Row(label: "Length") { NumberBox(value: now.height, range: limit.height, width: 64, label: "Paper length") { setCustom(now.width, $0) } }
                note("This printer takes \(fmt(limit.width.lowerBound, 0))–\(fmt(limit.width.upperBound, 0)) mm wide and \(fmt(limit.height.lowerBound, 0))–\(fmt(limit.height.upperBound, 0)) mm long.")
            }
            if !now.sameSize(as: settings.paper) {
                note("\(device) does not have \(settings.paper.title) (\(settings.paper.dimensions)). Using \(now.title).", warning: true)
            }
            Row(label: "Orientation") { Picker("Orientation", selection: bind(\.orientation)) { ForEach(PageOrientation.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize() }
        }
    }

    private func sizeLabel(_ p: PaperSize) -> some View { Text("\(p.title)  (\(p.dimensions))").tag(p.id) }

    private func note(_ s: String, warning: Bool = false) -> some View {
        Text(s).font(.system(size: 12)).foregroundStyle(warning ? Theme.yellow : Theme.muted).fixedSize(horizontal: false, vertical: true)
    }

    private func choose(_ id: String, _ now: PaperSize) {
        if id == PaperSize.customID { setCustom(now.width, now.height) }
        else if let p = choices.sizes.first(where: { $0.id == id }) { bind(\.paper).wrappedValue = p }
    }
    private func setCustom(_ w: Double, _ h: Double) {
        if let p = choices.customSize(w, h) { bind(\.paper).wrappedValue = p }
    }

    @ViewBuilder private func margins(_ l: PrintLayout) -> some View {
        let edge = l.settings.paper.unprintable(landscape: l.landscape)
        let short = min(l.paper.width, l.paper.height)
        Section2(title: "Margins") {
            Grid(horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow { side("Top", \.top, l, edge, short); side("Bottom", \.bottom, l, edge, short) }
                GridRow { side("Left", \.left, l, edge, short); side("Right", \.right, l, edge, short) }
            }
            HStack {
                Button("10 mm all round") { bind(\.margins).wrappedValue = PageMargins(10) }
                // Zero follows whatever edge the selected printer needs.
                Button("Smallest") { bind(\.margins).wrappedValue = PageMargins(0) }
                    .help("As close to the edge as this printer and paper allow")
            }.buttonStyle(PlateButton(wide: true))
            if edge != PageMargins(0) {
                note(edge == PageMargins(edge.top) ? "This printer needs at least \(fmt(edge.top, 1)) mm on every side."
                    : "This printer needs at least \(fmt(edge.top, 1)) mm top, \(fmt(edge.bottom, 1)) bottom, \(fmt(edge.left, 1)) left and \(fmt(edge.right, 1)) right.")
            }
            if settings.cutMarks == .corners, l.margins.right < edge.right + 3.6 {
                note("Labels start slightly further in, to leave room for the corner marks.")
            }
        }
    }

    private func side(_ name: String, _ path: WritableKeyPath<PageMargins, Double>, _ l: PrintLayout, _ edge: PageMargins, _ short: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.system(size: 12)).foregroundStyle(Theme.muted)
            NumberBox(value: l.margins[keyPath: path], range: edge[keyPath: path]...max(edge[keyPath: path], (short / 3).rounded(.down)), width: 58, label: "\(name) margin") {
                bind((\PrintSettings.margins).appending(path: path)).wrappedValue = $0
            }
        }
    }

    private var labels: some View {
        Section2(title: "Labels") {
            Row(label: "Space between labels") { NumberBox(value: settings.gapMM, range: PrintSettings.minimumGap...50, width: 48, label: "Space between labels") { bind(\.gapMM).wrappedValue = $0 } }
            Row(label: "Cutting guides") { Picker("Cutting guides", selection: bind(\.cutMarks)) { ForEach(CutMarks.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize() }
            Row(label: "Print panel names") { Toggle("Print panel names", isOn: bind(\.captions)).labelsHidden().toggleStyle(.switch) }
        }
    }

    private var panels: some View {
        Section2(title: "Panels") {
            HStack {
                Button("All") { store.edit("Change Printing") { p in for i in p.panels.indices { p.panels[i].printed = true } } }
                Button("None") { store.edit("Change Printing") { p in for i in p.panels.indices { p.panels[i].printed = false } } }
            }.buttonStyle(PlateButton(wide: true))
            ForEach(store.project.panels) { p in
                HStack(spacing: 6) {
                    Toggle(isOn: Binding(get: { p.printed }, set: { v in update(p.id) { $0.printed = v } })) { Text(p.name).font(.system(size: 13)).lineLimit(1) }
                        .toggleStyle(.checkbox)
                    Spacer(minLength: 4)
                    NumberBox(value: Double(p.copies), unit: "", range: 1...99, digits: 0, width: 38, label: "Copies of \(p.name)") { v in update(p.id) { $0.copies = Int(v) } }
                }
            }
        }
    }

    private func update(_ id: UUID, _ body: (inout PatchPanel) -> Void) {
        store.edit("Change Printing", key: "pr\(id)") { p in if let i = p.panels.firstIndex(where: { $0.id == id }) { body(&p.panels[i]) } }
    }

    private func run(testPage: Bool) {
        let op = LabelPrintView(project: project, testPage: testPage, printer: device).operation()
        if let window { op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil) } else { op.run() }
    }

    private func exportPDF() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "Patch panel labels"
        panel.message = "Print the PDF at 100 % (actual size)."
        let l = layout, p = project
        let done: (NSApplication.ModalResponse) -> Void = { r in
            guard r == .OK, let u = panel.url else { return }
            do { try l.pdf(project: p).write(to: u, options: .atomic); NSWorkspace.shared.activateFileViewerSelecting([u]) }
            catch { NSApp.presentError(error) }
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: done) } else { done(panel.runModal()) }
    }
}

struct WindowReader: NSViewRepresentable {
    @Binding var window: NSWindow?
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async { window = v.window }
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {}
}
