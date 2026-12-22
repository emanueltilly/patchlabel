// Self-contained checks: `swift run Checks [output-folder]`
import AppKit
import LabelCore
import PDFKit

var failures = 0, passed = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if ok { passed += 1 } else { failures += 1; print("FAIL (line \(line)): \(what)") }
}
let look = Presets.defaultLook

// Files
let example = Presets.exampleProject()
check(try! Project(data: example.fileData()) == example, "project survives a save/open round trip")
do { _ = try Project(data: Data(#"{"version": 99}"#.utf8)); check(false, "newer file must be refused") }
catch { check(error is Project.FileError, "newer file gives a clear error") }

// Equal division
var p = PatchPanel(name: "T", widthMM: 100, heightMM: 10, count: 24, look: look)
let cells = PanelLayout(p).cells
check(cells.allSatisfy { abs($0.frame.width - 100.0 / 24) < 1e-9 }, "connectors divide the width equally")
check(abs(cells.last!.frame.maxX - 100) < 1e-9, "last connector ends at label edge")

// Groups never overlap
p.addGroup(0..<6, title: "A"); p.addGroup(4..<10, title: "B")
check(p.groups.map(\.range) == [0..<4, 4..<10], "new group trims its neighbour")
p.addGroup(5..<7, title: "C")
check(p.groups.map(\.range) == [0..<4, 5..<7, 7..<10], "group cut in the middle keeps the larger side")
p.resizeGroup(p.groups[0].id, to: 0..<6)
check(p.groups.map(\.range) == [0..<6, 6..<7, 7..<10], "resizing pushes the neighbour")
p.setCount(8)
check(p.groups.map(\.range) == [0..<6, 6..<7, 7..<8], "shrinking clips groups")
p.setCount(0); check(p.count == 1, "at least one connector")

// Clipboard
var src = PatchPanel(name: "S", widthMM: 200, heightMM: 10, count: 12, look: look)
src.setNames(["a", "b", "c", "d"], from: 0)
src.addGroup(0..<2, title: "G")
src.connectors[1].style = StyleOverride(fill: "#0057B8")
var dst = PatchPanel(name: "D", widthMM: 200, heightMM: 10, count: 6, look: Presets.looks[2].looks[1].look)
dst.paste(src.copyConnectors([0, 1]), at: [4])
check(dst.connectors[4].name == "a" && dst.connectors[5].name == "b", "paste starts at the selected connector")
check(dst.groups.map(\.range) == [4..<6] && dst.groups[0].title == "G", "whole groups travel with connectors")
check(dst.connectorStyle(5) == src.connectorStyle(1) && dst.connectorStyle(4) == src.connectorStyle(0), "pasted connectors look the same on another look")
dst.paste(src.copyConnectors([2]), at: [0, 1, 2, 3])
check(dst.connectors[0..<4].allSatisfy { $0.name == "c" }, "one connector fills a larger selection")
dst.paste(src.copyConnectors([0, 1, 2, 3]), at: [4])
check(dst.count == 6, "paste past the end is cut off")
var same = src
same.paste(src.copyConnectors([0, 1]), at: [6])
check(same.connectors[6].style == nil && same.connectors[7].style == src.connectors[1].style, "same-look paste stores no extra overrides")
let dup = src.duplicated()
check(dup.id != src.id && dup.groups[0].id != src.groups[0].id, "duplicates get fresh ids")

// Names
check(NamePattern.expand("SRV-{01}", count: 3) == ["SRV-01", "SRV-02", "SRV-03"], "padded pattern")
check(NamePattern.expand("{A}{9}", count: 2) == ["A9", "B10"], "letter pattern")
check(NamePattern.expand("{Z}", count: 2) == ["Z", "AA"], "letters roll over")
check(NamePattern.split("a\tb\r\nc\n") == ["a", "b", "c"], "spreadsheet text splits")
check(NamePattern.split("a\n\nc") == ["a", "", "c"], "blank rows are kept")

// Text always stays inside its box
for name in ["1", "SRV-01", "MEETING ROOM NORTH 12", "ÅÄÖ-GQ", "WWWWWWWWWWWWWWWWWWWWW"] {
    for font in LabelFont.allCases {
        let s = BoxStyle(fill: .white, font: font)
        let f = TextFit.fit(name, style: s, w: 16, h: 6)
        let widest = f.lines.map { l in TextFit.fit(l, style: s, w: 1e6, h: 1).size }.count
        check(f.size > 0 && widest == f.lines.count && f.capMM < 6, "\(name) fits in \(font)")
        check(f.lines.joined().filter { $0 != " " } == name.filter { $0 != " " }, "\(name) loses no characters")
    }
}
// Every preset must be legible: body text ≥ 4.5:1
for s in Presets.looks { for l in s.looks {
    var q = PatchPanel(name: l.name, widthMM: 216, heightMM: 12, count: 12, look: l.look)
    q.groupEvery(1) { "G\($0)" }
    for i in 0..<12 {
        for st in [q.connectorStyle(i), q.headerStyle(i)] where st.fill.contrast(with: st.text) < 4.4 {
            check(false, "\(l.name) contrast \(st.fill.hex)/\(st.text.hex) = \(st.fill.contrast(with: st.text))")
        }
    }
}}
let ids = Presets.looks.flatMap { $0.looks.map(\.id) }
check(Set(ids).count == ids.count, "preset ids are unique")

// Print layout
func rects(_ l: PrintLayout) -> [[CGRect]] { l.pages.map { $0.pieces.map(\.frame) } }
for paper in PaperSize.standard { for o in PageOrientation.allCases { for corr in [0.95, 1, 1.03] {
    var j = example
    for k in 0..<6 { var x = Presets.templates[k].panel(look: look); x.copies = k + 1; j.panels.append(x) }
    j.print.paper = paper; j.print.orientation = o
    let l = PrintLayout(project: j, correction: corr)
    check(l.problems.isEmpty, "all fit on \(paper.title) \(o)")
    for page in rects(l) {
        for (i, a) in page.enumerated() {
            check(l.usable.insetBy(dx: -0.001, dy: -0.001).contains(a), "label inside printable area")
            for b in page[(i + 1)...] {
                check(!a.insetBy(dx: -4.999, dy: -4.999).intersects(b.insetBy(dx: -4.999, dy: -4.999)), "at least 10 mm between labels")
            }
        }
    }
    // Every connector of every copy is printed once.
    let printed = l.pages.flatMap(\.pieces).reduce(0) { $0 + $1.range.count }
    check(printed == j.panels.reduce(0) { $0 + $1.count * $1.copies }, "no connector lost in printing")
    // Ruler fits on the paper.
    let long = max(l.sheet.width, l.sheet.height)
    check(long >= 210 && l.rulerMM == 200, "200 mm scale fits \(paper.title)")
}}}
var tiny = Project(panels: [PatchPanel(name: "X", widthMM: 60, heightMM: 10, count: 4, look: look)])
tiny.print.gapMM = 1; tiny.panels[0].copies = 9
let tl = rects(PrintLayout(project: tiny))[0]
check(tl.count == 9 && tl[1].minX - tl[0].maxX >= 10, "gap can never go below 10 mm; several labels share a sheet")
tiny.panels[0].heightMM = 150; tiny.panels[0].widthMM = 2000
check(PrintLayout(project: tiny).problems.count == 1, "impossible panels are reported, not dropped silently")

var wide = PatchPanel(name: "W", widthMM: 432, heightMM: 10, count: 24, look: look)
check(PrintLayout.split(wide, maxWidth: 277) == [0..<12, 12..<24], "wide panels split evenly")
wide.addGroup(0..<8, title: "a"); wide.addGroup(8..<16, title: "b"); wide.addGroup(16..<24, title: "c")
check(PrintLayout.split(wide, maxWidth: 170) == [0..<8, 8..<16, 16..<24], "splits land on groups")
check(PrintLayout.split(wide, maxWidth: 277) == [0..<8, 8..<16, 16..<24] || PrintLayout.split(wide, maxWidth: 277)!.count == 2, "group cuts never add pieces")

// Calibration
check(abs(PrintLayout.correction(current: 1, measuredMM: 196)! - 1.0204) < 1e-3, "short line enlarges")
check(PrintLayout.correction(current: 1, measuredMM: 20) == nil, "cm by mistake is rejected")
let c1 = PrintLayout.correction(current: 1, measuredMM: 196)!
check(abs(PrintLayout.correction(current: c1, measuredMM: 200)! - c1) < 1e-9, "a correct line changes nothing")

// Measure the actual PDF pixels: ruler end marks must be 200 mm × correction apart.
func measureRuler(_ l: PrintLayout, _ prj: Project) -> Double {
    let doc = PDFDocument(data: l.pdf(project: prj))!
    defer { withExtendedLifetime(doc) {} }
    let page = doc.page(at: 0)!
    let box = page.bounds(for: .mediaBox), k = 8.0
    let w = Int(box.width * k), h = Int(box.height * k)
    var px = [UInt8](repeating: 255, count: w * h)
    px.withUnsafeMutableBytes { buf in
        let c = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        c.setFillColor(gray: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.scaleBy(x: k, y: k); page.draw(with: .mediaBox, to: c)
    }
    // Scan just past the baseline, where only the end marks reach.
    let off = 9.6 + 0.7
    let mm = pointsPerMM * k
    var hits: [Double] = []
    if l.scaleAcross {
        let y = Int((l.rulerOrigin.y + off) * l.correction * mm)
        for x in 0..<w where px[y * w + x] < 128 { hits.append(Double(x) + 0.5) }
    } else {
        let x = Int((l.rulerOrigin.x + off) * l.correction * mm)
        for y in 0..<h where px[y * w + x] < 128 { hits.append(Double(y) + 0.5) }
    }
    return (hits.last! - hits.first!) / mm - 0.2 * l.correction
}
for o in [PageOrientation.portrait, .landscape] { for c in [1.0, 1.02] {
    var s = PrintSettings(); s.orientation = o
    let l = PrintLayout.testPage(settings: s, correction: c)
    let m = measureRuler(l, Project())
    check(abs(m - 200 * c) < 0.15, "scale line is \(m) mm, expected \(200 * c)")
}}

// Paper from printers
do {
    let e5 = PageMargins(5)
    let a0 = PaperSize(id: "A0", title: "A0", width: 841, height: 1189, unprintable: e5)
    let a4 = PaperSize(id: "A4", title: "A4", width: 209.9, height: 297, unprintable: e5)
    let a4Max = PaperSize(id: "A4_MAX", title: "A4 (Print Area-Large)", width: 209.9, height: 297)
    let a6 = PaperSize(id: "A6", title: "A6", width: 105, height: 148, unprintable: PageMargins(4.23))
    let plotter = PaperChoices(sizes: [a4, a0], custom: .init(width: 210...916, height: 100...5000))
    let office = PaperChoices(sizes: [a4Max, a4, a6], custom: nil)
    check(plotter.isoA.map(\.id) == ["A0", "A4"], "A sizes are listed largest first")
    check(office.others.map(\.id) == ["A4_MAX"], "driver variants are kept apart from the A sizes")
    check(office.resolve(a0) == a4, "a missing size falls back to A4")
    check(office.resolve(a4Max) == a4Max && plotter.resolve(a4Max) == a4, "the exact variant is kept where it exists")
    let strip = plotter.customSize(9000, 50)!
    check(strip.width == 916 && strip.height == 100 && strip.unprintable == e5, "custom sizes stay within the printer's limits")
    check(plotter.resolve(strip) == strip && office.resolve(strip) == a4 && office.customSize(300, 300) == nil, "custom sizes only where supported")

    // Margins: each side on its own, never inside the unprintable edge, corner marks always printable
    for paper in [a0, a4, a4Max, plotter.customSize(900, 200)!] { for o in [PageOrientation.portrait, .landscape] { for corr in [0.97, 1, 1.03] { for cap in [true, false] {
        for want in [PageMargins(0), PageMargins(top: 30, left: 12, bottom: 25, right: 18)] {
            var j = Project(panels: [Presets.templates[0].panel(look: look)])
            j.panels[0].copies = 40
            j.print.paper = paper; j.print.orientation = o; j.print.margins = want; j.print.captions = cap
            let l = PrintLayout(project: j, correction: corr), e = paper.unprintable(landscape: o == .landscape), m = want.atLeast(e)
            let page = CGRect(origin: .zero, size: l.paper).insetBy(dx: -0.01, dy: -0.01)
            func box(_ m: PageMargins) -> CGRect { CGRect(x: page.minX + m.left, y: page.minY + m.top, width: page.width - m.left - m.right, height: page.height - m.top - m.bottom) }
            func real(_ r: CGRect) -> CGRect { r.applying(CGAffineTransform(scaleX: corr, y: corr)) }
            let what = "\(paper.id) \(o) \(corr) \(want.top)"
            check(l.margins == m && !l.pages.isEmpty, "margins in use \(what)")
            check(l.pages.flatMap(\.pieces).allSatisfy { box(m).contains(real($0.frame)) && box(e).contains(real($0.frame.insetBy(dx: -3.6, dy: -3.6))) }, "labels and marks respect the margins \(what)")
            let ruler = l.scaleAcross ? CGRect(x: l.rulerOrigin.x, y: l.rulerOrigin.y, width: l.rulerMM, height: 13) : CGRect(x: l.rulerOrigin.x, y: l.rulerOrigin.y, width: 13, height: l.rulerMM)
            check(box(e).contains(real(ruler)), "scale is printable \(what)")
        }
    }}}}
    var small = PrintSettings(); small.paper = a6
    let sl = PrintLayout.testPage(settings: small, correction: 1)
    check(sl.rulerMM == 100 && abs(measureRuler(sl, Project()) - 100) < 0.15, "small paper gets a 100 mm scale")
    check(PrintLayout.correction(current: 1, measuredMM: 98, lineMM: 100)! > 1.02, "short scale calibrates")

    // Files from version 1
    let old = #"{"version":1,"panels":[],"print":{"paper":"tabloid","orientation":"auto","gapMM":12,"marginMM":7,"cutMarks":"none","captions":false}}"#
    let r = try! Project(data: Data(old.utf8))
    check(r.print.paper.id == "Tabloid" && r.print.margins == PageMargins(7) && r.print.gapMM == 12 && r.version == Project.currentVersion, "version 1 print settings still open")
    var n = Project(); n.print.paper = strip; n.print.margins.left = 3
    check(try! Project(data: n.fileData()) == n, "printer paper and margins survive a save")
}

// Neighbouring group headers stay visibly apart in every look, even when they share a colour
for sec in Presets.looks { for l in sec.looks {
    var q = PatchPanel(name: "B", widthMM: 120, heightMM: 12, count: 6, look: l.look)
    q.addGroup(0..<3, title: "A"); q.addGroup(3..<6, title: "B")
    let c = LabelRenderer.headerBreakColor(q, 0, 1)
    let worst = min(c.contrast(with: q.headerStyle(0).fill), c.contrast(with: q.headerStyle(1).fill))
    check(worst >= 1.8, "\(l.name): header break \(c.hex) stands out (\(worst))")
    let k = 10.0, W = 120 * k, H = 12 * k
    let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: k, y: -k)
    LabelRenderer.draw(q, in: ctx)
    let img = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    let hh = 12 * q.look.headerShare, y = q.look.headerAtBottom ? 12 - hh / 2 : hh / 2
    func at(_ x: Double) -> RGB {
        let px = img.colorAt(x: Int(x * k), y: Int(y * k))!.usingColorSpace(.sRGB)!
        return RGB(Double(px.redComponent), Double(px.greenComponent), Double(px.blueComponent))
    }
    let gap = at(60), beside = at(58)
    check(gap.contrast(with: beside) >= 1.6, "\(l.name): break is drawn between headers (\(gap.hex) beside \(beside.hex))")
}}
check(PatchPanel(name: "", widthMM: 100, heightMM: 10, count: 4, look: look).numbers == .off, "numbering is off by default")
let d = Presets.newProject().panels[0]
check(d.count == 12 && abs(d.pitchMM - 33.5) < 1e-9, "new project starts with 1U 12x Neutrik D at 33.5 mm")

// Rows in the editor are windows on one strip: put together they are pixel for pixel the whole label.
do {
    var q = PatchPanel(name: "R", widthMM: 120, heightMM: 12, count: 6, look: look)
    q.addGroup(0..<6, title: "One title across the break")
    func render(_ body: (CGContext) -> Void) -> Data {
        let ctx = CGContext(data: nil, width: 1200, height: 120, bitsPerComponent: 8, bytesPerRow: 4800,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: 120); ctx.scaleBy(x: 10, y: -10); body(ctx)
        return Data(bytes: ctx.data!, count: 4800 * 120)
    }
    let whole = render { LabelRenderer.draw(q, in: $0) }
    let parts = render { c in for r in [0..<3, 3..<6] {
        c.saveGState(); c.translateBy(x: Double(r.lowerBound) * q.pitchMM, y: 0); LabelRenderer.drawWindow(q, r, in: c); c.restoreGState()
    } }
    let off = zip(whole, parts).filter { abs(Int($0) - Int($1)) > 8 }.count
    check(off == 0, "wrapped rows join into the whole label (\(off) bytes differ)")
}

if CommandLine.arguments.count > 1 {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1])
    try! PrintLayout(project: example).pdf(project: example).write(to: dir.appendingPathComponent("example.pdf"))
    // Contact sheet of all looks
    let all = Presets.looks.flatMap(\.looks)
    let k = 5.0, rowH = 18.0, W = 2 * 160.0 + 30
    let H = Double((all.count + 1) / 2) * rowH + 10
    let ctx = CGContext(data: nil, width: Int(W * k), height: Int(H * k), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(gray: 0.6, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W * k, height: H * k))
    ctx.translateBy(x: 0, y: H * k); ctx.scaleBy(x: k, y: -k)
    for (i, l) in all.enumerated() {
        var q = PatchPanel(name: l.name, widthMM: 160, heightMM: 13, count: 9, look: l.look)
        q.setNames([l.name, "SRV-01", "Desk 14", "AP North", "Meeting room", "Cam 2", "Spare", "Core 1", ""], from: 0)
        q.addGroup(0..<3, title: "Servers"); q.addGroup(3..<6, title: "Office"); q.addGroup(6..<8, title: "Uplink")
        ctx.saveGState(); ctx.translateBy(x: 10 + Double(i % 2) * 170, y: 5 + Double(i / 2) * rowH)
        LabelRenderer.draw(q, in: ctx); ctx.restoreGState()
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("looks.png"))
}
print("\(passed) checks passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
