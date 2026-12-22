import CoreGraphics
import CoreText
import Foundation

public let pointsPerMM = 72.0 / 25.4

/// Places labels on pages. All values are in true mm on paper.
public struct PrintLayout {
    public struct Piece: Hashable {
        public var panelIndex: Int
        public var range: Range<Int>
        public var part: Int
        public var parts: Int
        public var frame: CGRect
    }
    public struct Page { public var pieces: [Piece] }
    public struct Problem: Hashable, Identifiable {
        public var panelID: UUID
        public var message: String
        public var id: String { panelID.uuidString + message }
    }

    /// Length of the printed reference line on paper that has room for it.
    public static let referenceMM = 200.0
    static let rulerBand = 13.0
    static let rulerGap = 6.0
    static let captionHeight = 4.0
    /// How far corner marks reach outside a label.
    static let cutMarkReach = 3.6

    public var pages: [Page] = []
    public var problems: [Problem] = []
    public var landscape = false
    /// Physical paper in mm, as oriented.
    public var paper: CGSize
    /// Printer correction. 1.02 enlarges everything by 2 %.
    public var correction: Double
    /// Paper size measured in label mm, i.e. divided by the correction.
    public var sheet: CGSize
    public var settings: PrintSettings
    public var usable: CGRect
    public var rulerOrigin: CGPoint
    /// Length of the reference line on this paper: 200 mm, or less on small sheets.
    public var rulerMM: Double
    /// The line runs across the page rather than up it. Differs from `landscape` for custom sheets wider than long.
    public var scaleAcross: Bool { paper.width > paper.height }
    /// Margins in use, in true mm: the chosen ones, but never inside the printer's unprintable edges.
    public var margins: PageMargins
    /// Panels that had to be split over several strips.
    public var splitPanels: Set<Int> = []

    public init(project: Project, correction: Double = 1) {
        let s = project.print
        switch s.orientation {
        case .portrait: self = PrintLayout(project, false, correction)
        case .landscape: self = PrintLayout(project, true, correction)
        case .auto:
            // Fewest problems, then fewest cuts, then fewest pages.
            let a = PrintLayout(project, false, correction), b = PrintLayout(project, true, correction)
            func score(_ l: PrintLayout) -> [Int] {
                [l.problems.count, l.pages.reduce(0) { $0 + $1.pieces.count }, l.pages.count]
            }
            self = score(b).lexicographicallyPrecedes(score(a)) ? b : a
        }
    }

    /// A page with only the reference scale.
    public static func testPage(settings: PrintSettings, correction: Double) -> PrintLayout {
        var p = Project()
        p.print = settings
        if p.print.orientation == .auto { p.print.orientation = .landscape }
        var l = PrintLayout(project: p, correction: correction)
        l.pages = [Page(pieces: [])]
        return l
    }

    private init(_ project: Project, _ landscape: Bool, _ correction: Double) {
        settings = project.print
        self.landscape = landscape
        self.correction = correction
        let ps = settings.paper
        paper = landscape ? CGSize(width: ps.height, height: ps.width) : CGSize(width: ps.width, height: ps.height)
        sheet = CGSize(width: paper.width / correction, height: paper.height / correction)
        let scaleAcross = paper.width > paper.height
        let edge = ps.unprintable(landscape: landscape)
        margins = settings.margins.atLeast(edge)
        let gap = max(settings.gapMM, PrintSettings.minimumGap)
        let cap = settings.captions ? Self.captionHeight : 0
        // Corner marks may use the margin but not the unprintable edge. Captions and the scale already leave room for them.
        let reach = settings.cutMarks == .corners ? Self.cutMarkReach : 0
        let l = max(margins.left / correction, scaleAcross ? edge.left / correction + reach : 0)
        let r = max(margins.right / correction, edge.right / correction + reach)
        let t = max(margins.top / correction, settings.captions ? 0 : edge.top / correction + reach)
        let b = max(margins.bottom / correction, scaleAcross ? 0 : edge.bottom / correction + reach)
        var u = CGRect(x: l, y: t, width: max(sheet.width - l - r, 0), height: max(sheet.height - t - b, 0))
        // The scale runs along the long edge, between the margins if there is room, otherwise anywhere printable.
        func place(_ length: Double, _ near: Double, _ far: Double, _ edgeNear: Double, _ edgeFar: Double) -> (at: Double, mm: Double) {
            let a = near / correction, z = length - far / correction
            if z - a >= Self.referenceMM { return ((a + z - Self.referenceMM) / 2, Self.referenceMM) }
            let ea = edgeNear / correction, ez = length - edgeFar / correction
            let mm = [Self.referenceMM, 150, 100].first { $0 <= ez - ea } ?? 50
            return ((ea + ez - mm) / 2, mm)
        }
        let band = Self.rulerBand + Self.rulerGap
        if scaleAcross {
            let p = place(sheet.width, margins.left, margins.right, edge.left, edge.right)
            rulerMM = p.mm
            rulerOrigin = CGPoint(x: p.at, y: sheet.height - b - Self.rulerBand)
            u.size.height = max(u.height - band, 0)
        } else {
            let p = place(sheet.height, margins.top, margins.bottom, edge.top, edge.bottom)
            rulerMM = p.mm
            rulerOrigin = CGPoint(x: u.minX, y: p.at)
            u.origin.x += band
            u.size.width = max(u.width - band, 0)
        }
        u.origin.y += cap
        u.size.height = max(u.height - cap, 0)
        usable = u

        struct Shelf { var page: Int; var y, height, x: Double }
        var shelves: [Shelf] = []
        var nextY: [Double] = []
        let eps = 1e-6

        for (pi, panel) in project.panels.enumerated() where panel.printed && panel.copies > 0 {
            guard panel.heightMM <= u.height + eps else {
                problems.append(.init(panelID: panel.id, message: "“\(panel.name)” is taller than the printable area (\(fmt(u.height)) mm)."))
                continue
            }
            guard let ranges = Self.split(panel, maxWidth: u.width + eps) else {
                problems.append(.init(panelID: panel.id, message: "“\(panel.name)” has connectors wider than the printable area (\(fmt(u.width)) mm)."))
                continue
            }
            if ranges.count > 1 { splitPanels.insert(pi) }
            for _ in 0..<panel.copies {
                for (k, r) in ranges.enumerated() {
                    let w = panel.pitchMM * Double(r.count), h = panel.heightMM
                    let si: Int
                    if let hit = shelves.firstIndex(where: { h <= $0.height + eps && $0.x + w <= u.maxX + eps }) {
                        si = hit
                    } else {
                        let page: Int
                        if let p = nextY.firstIndex(where: { $0 + h <= u.maxY + eps }) { page = p } else {
                            nextY.append(u.minY); pages.append(Page(pieces: [])); page = nextY.count - 1
                        }
                        shelves.append(Shelf(page: page, y: nextY[page], height: h, x: u.minX))
                        nextY[page] += h + gap
                        si = shelves.count - 1
                    }
                    let s = shelves[si]
                    pages[s.page].pieces.append(Piece(panelIndex: pi, range: r, part: k + 1, parts: ranges.count,
                                                      frame: CGRect(x: s.x, y: s.y, width: w, height: h)))
                    shelves[si].x += w + gap
                }
            }
        }
    }

    /// Cuts a strip at connector edges into the fewest pieces that fit, moving cuts to group edges where that is free.
    public static func split(_ p: PatchPanel, maxWidth: Double) -> [Range<Int>]? {
        let per = Int(((maxWidth + 1e-9) / p.pitchMM).rounded(.down))
        guard per >= 1 else { return nil }
        var out: [Range<Int>] = [], s = 0
        while s < p.count {
            var e = min(s + per, p.count)
            if e < p.count {
                func pieces(_ n: Int) -> Int { (n + per - 1) / per }
                let remaining = pieces(p.count - e)
                if let gi = p.groupIndex(at: e), p.groups[gi].start < e, p.groups[gi].start > s,
                   pieces(p.count - p.groups[gi].start) <= remaining {
                    e = p.groups[gi].start
                } else if remaining == 1 {
                    // Otherwise prefer even halves over a long strip and a stub.
                    let even = s + (p.count - s + 1) / 2
                    if p.groupIndex(at: even).map({ p.groups[$0].start == even }) ?? true, p.count - even <= per { e = even }
                }
            }
            out.append(s..<e)
            s = e
        }
        return out
    }

    public var labelCount: Int { pages.reduce(0) { $0 + $1.pieces.count } }

    // MARK: Drawing

    /// Draws one page into a context measured in true paper mm, origin top-left, y down.
    public func draw(page index: Int, project: Project, in ctx: CGContext) {
        guard pages.indices.contains(index) else { return }
        ctx.saveGState()
        ctx.scaleBy(x: correction, y: correction)
        for piece in pages[index].pieces where project.panels.indices.contains(piece.panelIndex) {
            let panel = project.panels[piece.panelIndex]
            ctx.saveGState()
            ctx.translateBy(x: piece.frame.minX, y: piece.frame.minY)
            LabelRenderer.draw(panel, range: piece.range, in: ctx)
            ctx.restoreGState()
            drawCutMarks(piece.frame, ctx)
            if settings.captions {
                var t = panel.name
                if piece.parts > 1 {
                    t += "  ·  part \(piece.part) of \(piece.parts)  (\(panel.numberText(piece.range.lowerBound))–\(panel.numberText(piece.range.upperBound - 1)))"
                }
                t += "  ·  \(fmt(piece.frame.width)) × \(fmt(piece.frame.height)) mm"
                caption(t, in: CGRect(x: piece.frame.minX + 1, y: piece.frame.minY - 3.9, width: piece.frame.width - 2, height: 2.4), ctx)
            }
        }
        drawRuler(index, ctx)
        ctx.restoreGState()
    }

    private func drawCutMarks(_ f: CGRect, _ ctx: CGContext) {
        ctx.setStrokeColor(CGColor(gray: 0.35, alpha: 1))
        ctx.setLineWidth(0.12)
        switch settings.cutMarks {
        case .none: break
        case .outline: ctx.stroke(f.insetBy(dx: -0.06, dy: -0.06))
        case .corners:
            let a = 0.8, b = Self.cutMarkReach
            for x in [f.minX, f.maxX] {
                for (y, d) in [(f.minY, -1.0), (f.maxY, 1.0)] {
                    ctx.move(to: CGPoint(x: x, y: y + a * d)); ctx.addLine(to: CGPoint(x: x, y: y + b * d))
                }
            }
            for y in [f.minY, f.maxY] {
                for (x, d) in [(f.minX, -1.0), (f.maxX, 1.0)] {
                    ctx.move(to: CGPoint(x: x + a * d, y: y)); ctx.addLine(to: CGPoint(x: x + b * d, y: y))
                }
            }
            ctx.strokePath()
        }
    }

    private static let captionStyle = BoxStyle(fill: .white, text: "#444444", font: .helvetica, bold: false, uppercase: false, align: .left)

    private func caption(_ t: String, in r: CGRect, _ ctx: CGContext, align: LabelAlign = .left, bold: Bool = false) {
        var s = Self.captionStyle
        s.align = align
        s.bold = bold
        let f = TextFit.fit(t, style: s, w: r.width, h: r.height, maxLines: 1)
        TextFit.draw(f, size: f.size, style: s, in: r, ctx)
    }

    private func drawRuler(_ index: Int, _ ctx: CGContext) {
        let len = rulerMM, k = len / Self.referenceMM
        ctx.saveGState()
        if scaleAcross {
            ctx.translateBy(x: rulerOrigin.x, y: rulerOrigin.y)
        } else {
            ctx.translateBy(x: rulerOrigin.x, y: rulerOrigin.y + len)
            ctx.rotate(by: -.pi / 2)
        }
        // Local space: `len` mm wide, 13 mm tall.
        let base = 9.6
        ctx.setStrokeColor(RGB.ink.cg)
        ctx.setLineWidth(0.2)
        ctx.move(to: CGPoint(x: 0, y: base)); ctx.addLine(to: CGPoint(x: len, y: base))
        ctx.strokePath()
        ctx.setLineWidth(0.12)
        for mm in 1..<Int(len) {
            let t = mm % 10 == 0 ? 2.6 : mm % 5 == 0 ? 1.8 : 1.0
            ctx.move(to: CGPoint(x: Double(mm), y: base)); ctx.addLine(to: CGPoint(x: Double(mm), y: base - t))
        }
        ctx.strokePath()
        // End stops: the measured distance is between the centres of these lines.
        ctx.setLineWidth(0.2)
        for x in [0, len] { ctx.move(to: CGPoint(x: x, y: base - 5)); ctx.addLine(to: CGPoint(x: x, y: base + 1.4)) }
        ctx.strokePath()
        for mm in stride(from: 10, to: Int(len), by: 10) {
            caption(String(mm), in: CGRect(x: Double(mm) - 4, y: base - 5.3, width: 8, height: 2.6), ctx, align: .center)
        }
        caption("REFERENCE SCALE — THIS LINE MUST MEASURE \(fmt(len)) mm BETWEEN THE END MARKS", in: CGRect(x: 0.8, y: 0.6, width: 130 * k, height: 2.9), ctx, bold: true)
        caption("Correction \(String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), correction * 100)) %   ·   Page \(index + 1) of \(pages.count)",
                in: CGRect(x: 132 * k, y: 0.6, width: 67 * k, height: 2.9), ctx, align: .right)
        caption("Not \(fmt(len)) mm? Enter what you measured in PatchLabel ▸ Print ▸ Scale check, then print again at 100 % / actual size.",
                in: CGRect(x: 0.8, y: 10.4, width: len - 2, height: 2.6), ctx)
        ctx.restoreGState()
    }

    /// New correction after measuring the reference line on a page printed with `current`.
    public static func correction(current: Double, measuredMM: Double, lineMM: Double = referenceMM) -> Double? {
        guard (0.75...1.25).contains(measuredMM / lineMM) else { return nil }
        let c = current * lineMM / measuredMM
        return (0.8...1.25).contains(c) ? c : nil
    }

    // MARK: PDF

    public func pdf(project: Project) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: paper.width * pointsPerMM, height: paper.height * pointsPerMM)
        let ctx = CGContext(consumer: CGDataConsumer(data: data as CFMutableData)!, mediaBox: &box, nil)!
        for i in pages.indices {
            ctx.beginPDFPage(nil)
            ctx.translateBy(x: 0, y: box.height)
            ctx.scaleBy(x: pointsPerMM, y: -pointsPerMM)
            draw(page: i, project: project, in: ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }
}

/// 18 → "18", 18.25 → "18.25"
public func fmt(_ v: Double, _ digits: Int = 2) -> String {
    var s = String(format: "%.\(digits)f", v)
    while s.contains("."), s.hasSuffix("0") || s.hasSuffix(".") { s.removeLast() }
    return s
}
