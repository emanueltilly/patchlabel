import CoreGraphics
import Foundation

/// Geometry of a panel (or a part of it), in mm with a top-left origin.
public struct PanelLayout {
    public struct Cell {
        public var index: Int
        public var frame: CGRect
    }
    public struct Header {
        public var groupIndex: Int
        public var id: UUID
        public var frame: CGRect
        public var range: Range<Int>
    }
    public var range: Range<Int>
    public var size: CGSize
    public var cells: [Cell]
    public var headers: [Header]

    public init(_ p: PatchPanel, range: Range<Int>? = nil) {
        let r = (range ?? 0..<p.count).clamped(to: 0..<p.count)
        self.range = r
        let pitch = p.pitchMM, h = p.heightMM
        size = CGSize(width: pitch * Double(r.count), height: h)
        let hh = h * min(max(p.look.headerShare, 0.15), 0.7)
        cells = r.map { i in
            let x = Double(i - r.lowerBound) * pitch
            let grouped = p.groupIndex(at: i) != nil
            let y = grouped && !p.look.headerAtBottom ? hh : 0
            return Cell(index: i, frame: CGRect(x: x, y: y, width: pitch, height: grouped ? h - hh : h))
        }
        headers = p.groups.enumerated().compactMap { gi, g in
            let v = g.range.clamped(to: r)
            guard !v.isEmpty else { return nil }
            return Header(groupIndex: gi, id: g.id,
                          frame: CGRect(x: Double(v.lowerBound - r.lowerBound) * pitch,
                                        y: p.look.headerAtBottom ? h - hh : 0,
                                        width: Double(v.count) * pitch, height: hh),
                          range: v)
        }
    }
}

public enum LabelRenderer {
    /// Smallest capital height that reads comfortably on a rack.
    public static let readableMM = 1.3

    struct CellText {
        var number: (text: String, rect: CGRect, style: BoxStyle)?
        var name: (text: String, rect: CGRect)?
    }

    /// Where the pattern leaves room for text.
    static func contentRect(_ f: CGRect, _ s: BoxStyle) -> CGRect {
        var r = f.insetBy(dx: min(1.0, f.width * 0.07), dy: min(0.7, f.height * 0.08))
        switch s.pattern {
        case .none: break
        case .hatch: break
        case .hazardEnds:
            let e = endWidth(f)
            r = r.insetBy(dx: e, dy: 0)
        case .hazardBand, .barBottom: r.size.height -= bandHeight(f)
        case .barTop: r.origin.y += bandHeight(f); r.size.height -= bandHeight(f)
        case .barLeft: let w = sideWidth(f); r.origin.x += w; r.size.width -= w
        case .frame: r = r.insetBy(dx: frameInset(f) + 0.3, dy: frameInset(f) + 0.2)
        }
        return r.width > 0 && r.height > 0 ? r : f
    }
    static func endWidth(_ f: CGRect) -> Double { min(f.height * 1.1, f.width * 0.16) }
    static func bandHeight(_ f: CGRect) -> Double { min(max(f.height * 0.2, 0.8), 2.2) }
    static func sideWidth(_ f: CGRect) -> Double { min(max(f.width * 0.09, 0.8), 2.5) }
    static func frameInset(_ f: CGRect) -> Double { min(0.5, f.height * 0.07) }

    /// Keeps text clear of the outer border, which is drawn over the cells.
    static func insideBorder(_ f: CGRect, _ p: PatchPanel) -> CGRect {
        let b = p.look.borderMM * 0.8
        let r = f.intersection(CGRect(x: -1, y: b, width: p.widthMM + 2, height: max(p.heightMM - b * 2, 0.1)))
        return r.isNull ? f : r
    }

    static func cased(_ t: String, _ s: BoxStyle) -> String { s.uppercase ? t.uppercased() : t }

    static func cellText(_ p: PatchPanel, _ i: Int, _ frame: CGRect, _ s: BoxStyle) -> CellText {
        let c = contentRect(insideBorder(frame, p), s)
        let name = cased(p.connectors[i].name.trimmingCharacters(in: .whitespacesAndNewlines), s)
        let num = p.numberText(i)
        if p.numbers == .off { return CellText(number: nil, name: name.isEmpty ? nil : (name, c)) }
        // An unnamed port shows its number at full size.
        if name.isEmpty { return CellText(number: nil, name: (num, c)) }
        var ns = s
        ns.align = .center
        switch p.numbers {
        case .left where !s.vertical:
            let w = min(c.width * 0.3, c.height * 0.8)
            let gap = min(0.5, w * 0.15)
            let sz = CGRect(x: c.minX, y: c.minY + c.height * 0.12, width: w - gap, height: c.height * 0.76)
            return CellText(number: (num, sz, ns), name: (name, CGRect(x: c.minX + w, y: c.minY, width: c.width - w, height: c.height)))
        default:
            ns.vertical = false
            let h = min(c.height * 0.36, 3.6)
            return CellText(number: (num, CGRect(x: c.minX, y: c.minY, width: c.width, height: h), ns),
                            name: (name, CGRect(x: c.minX, y: c.minY + h, width: c.width, height: c.height - h)))
        }
    }

    static func fit(_ text: String, _ r: CGRect, _ s: BoxStyle, lines: Int = 3) -> TextFit.Fitted {
        s.vertical ? TextFit.fit(text, style: s, w: r.height, h: r.width, maxLines: lines)
                   : TextFit.fit(text, style: s, w: r.width, h: r.height, maxLines: lines)
    }

    /// One shared size per font for automatic text. A few very long names shrink themselves instead of everything.
    struct SizeClass: Hashable { var font: LabelFont; var bold, vertical, bare: Bool }

    static func sharedCaps(_ p: PatchPanel) -> [SizeClass: Double] {
        guard p.look.matchSizes else { return [:] }
        var caps: [SizeClass: [Double]] = [:]
        for cell in PanelLayout(p).cells {
            let s = p.connectorStyle(cell.index)
            guard s.letterMM <= 0, let n = cellText(p, cell.index, cell.frame, s).name else { continue }
            let c = fit(n.text, n.rect, s).capMM
            if c > 0 { caps[sizeClass(p, cell.index, s), default: []].append(c) }
        }
        return caps.mapValues { v in
            let v = v.sorted()
            return max(v[0], v[v.count / 2] * 0.62)
        }
    }

    static func sizeClass(_ p: PatchPanel, _ i: Int, _ s: BoxStyle) -> SizeClass {
        SizeClass(font: s.font, bold: s.bold, vertical: s.vertical,
                  bare: p.connectors[i].name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    static func size(_ f: TextFit.Fitted, _ s: BoxStyle, shared: Double?) -> Double {
        guard f.capMM > 0 else { return 0 }
        let cap = s.letterMM > 0 ? min(s.letterMM, f.capMM) : min(shared ?? f.capMM, f.capMM)
        return f.size * cap / f.capMM
    }

    /// Connectors whose name ends up smaller than is comfortable to read.
    public static func hardToRead(_ p: PatchPanel) -> [Int] {
        let shared = sharedCaps(p)
        return PanelLayout(p).cells.compactMap { cell in
            let s = p.connectorStyle(cell.index)
            guard let n = cellText(p, cell.index, cell.frame, s).name else { return nil }
            let f = fit(n.text, n.rect, s)
            guard f.capMM > 0 else { return nil }
            let cap = f.capMM * size(f, s, shared: shared[sizeClass(p, cell.index, s)]) / f.size
            return cap < readableMM ? cell.index : nil
        }
    }

    // MARK: Drawing

    /// Draws into a context whose unit is mm, origin top-left, y down.
    public static func draw(_ p: PatchPanel, range: Range<Int>? = nil, in ctx: CGContext) {
        let l = PanelLayout(p, range: range)
        let look = p.look
        let bounds = CGRect(origin: .zero, size: l.size)
        ctx.saveGState()
        ctx.clip(to: bounds)
        fillRect(bounds, look.connector.fill, ctx)

        let shared = sharedCaps(p)
        for c in l.cells {
            let s = p.connectorStyle(c.index)
            drawBox(c.frame, s, ctx)
            let t = cellText(p, c.index, c.frame, s)
            if let n = t.number {
                let f = fit(n.text, n.rect, n.style, lines: 1)
                TextFit.draw(f, size: f.size, style: n.style, in: n.rect, ctx)
            }
            if let n = t.name {
                let f = fit(n.text, n.rect, s)
                TextFit.draw(f, size: size(f, s, shared: shared[sizeClass(p, c.index, s)]), style: s, in: n.rect, ctx)
            }
        }

        for h in l.headers {
            let s = p.headerStyle(h.groupIndex)
            drawBox(h.frame, s, ctx)
            let r = contentRect(insideBorder(h.frame, p), s).insetBy(dx: min(0.6, h.frame.width * 0.03) + headerBreakMM(p) / 2, dy: 0)
            let text = cased(p.groups[h.groupIndex].title, s)
            let f = fit(text, r, s, lines: 2)
            TextFit.draw(f, size: size(f, s, shared: nil), style: s, in: r, ctx)
        }

        drawDividers(p, l, ctx)
        drawHeaderBreaks(p, l, ctx)
        if look.borderMM > 0 {
            ctx.setStrokeColor(look.borderColor.cg)
            ctx.setLineWidth(look.borderMM)
            ctx.stroke(bounds.insetBy(dx: look.borderMM / 2, dy: look.borderMM / 2))
        }
        ctx.restoreGState()
    }

    /// Draws the whole strip but shows only `window`, as if the finished label had been cut there:
    /// a title across the cut continues on the other side instead of being repeated.
    public static func drawWindow(_ p: PatchPanel, _ window: Range<Int>, in ctx: CGContext) {
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: Double(window.count) * p.pitchMM, height: p.heightMM))
        ctx.translateBy(x: -Double(window.lowerBound) * p.pitchMM, y: 0)
        draw(p, in: ctx)
        ctx.restoreGState()
    }

    static func fillRect(_ r: CGRect, _ c: RGB, _ ctx: CGContext) {
        // Without antialiasing neighbouring cells meet without a hairline.
        ctx.setShouldAntialias(false)
        ctx.setFillColor(c.cg)
        ctx.fill(r)
        ctx.setShouldAntialias(true)
    }

    static func drawBox(_ f: CGRect, _ s: BoxStyle, _ ctx: CGContext) {
        fillRect(f, s.fill, ctx)
        switch s.pattern {
        case .none: break
        case .barBottom:
            fillRect(CGRect(x: f.minX, y: f.maxY - bandHeight(f), width: f.width, height: bandHeight(f)), s.patternColor, ctx)
        case .barTop:
            fillRect(CGRect(x: f.minX, y: f.minY, width: f.width, height: bandHeight(f)), s.patternColor, ctx)
        case .barLeft:
            fillRect(CGRect(x: f.minX, y: f.minY, width: sideWidth(f), height: f.height), s.patternColor, ctx)
        case .hazardBand:
            stripes(CGRect(x: f.minX, y: f.maxY - bandHeight(f), width: f.width, height: bandHeight(f)),
                    stripe: 1.4, s.patternColor, ctx)
        case .hazardEnds:
            let e = endWidth(f), w = min(1.8, max(e * 0.4, 0.7))
            stripes(CGRect(x: f.minX, y: f.minY, width: e, height: f.height), stripe: w, s.patternColor, ctx)
            stripes(CGRect(x: f.maxX - e, y: f.minY, width: e, height: f.height), stripe: w, s.patternColor, ctx)
        case .hatch:
            stripes(f, stripe: 0.9, s.fill.mixed(with: s.patternColor, 0.16), ctx)
        case .frame:
            let i = frameInset(f)
            ctx.setStrokeColor(s.patternColor.cg)
            ctx.setLineWidth(min(0.35, f.height * 0.05))
            ctx.stroke(f.insetBy(dx: i + 0.15, dy: i + 0.15))
        }
    }

    static func stripes(_ r: CGRect, stripe: Double, _ c: RGB, _ ctx: CGContext) {
        guard r.width > 0, r.height > 0 else { return }
        ctx.saveGState()
        ctx.clip(to: r)
        ctx.setFillColor(c.cg)
        var x = r.minX - r.height - stripe * 2
        while x < r.maxX + stripe {
            ctx.move(to: CGPoint(x: x, y: r.maxY))
            ctx.addLine(to: CGPoint(x: x + r.height, y: r.minY))
            ctx.addLine(to: CGPoint(x: x + r.height + stripe, y: r.minY))
            ctx.addLine(to: CGPoint(x: x + stripe, y: r.maxY))
            ctx.closePath()
            x += stripe * 2
        }
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// Width of the gap cut through the header band where one group ends and the next begins.
    public static func headerBreakMM(_ p: PatchPanel) -> Double { min(max(p.look.groupDividerMM, 1.0), p.pitchMM * 0.25) }

    /// Colour of that gap: the connector colour when it stands out from both headers, otherwise whatever does.
    public static func headerBreakColor(_ p: PatchPanel, _ a: Int?, _ b: Int?) -> RGB {
        let fills = [a, b].compactMap { $0 }.map { p.headerStyle($0).fill }
        let worst = { (c: RGB) in fills.map { c.contrast(with: $0) }.min() ?? 21 }
        let options = [p.look.connector.fill, p.look.dividerColor, .white, .ink]
        return options.first { worst($0) >= 2.5 } ?? options.max { worst($0) < worst($1) }!
    }

    /// Keeps neighbouring group headers visibly apart, even when they share a colour.
    static func drawHeaderBreaks(_ p: PatchPanel, _ l: PanelLayout, _ ctx: CGContext) {
        guard !l.headers.isEmpty else { return }
        let hh = p.heightMM * min(max(p.look.headerShare, 0.15), 0.7)
        let y = p.look.headerAtBottom ? p.heightMM - hh : 0
        let w = headerBreakMM(p)
        for c in l.cells.dropFirst() {
            let a = p.groupIndex(at: c.index - 1), b = p.groupIndex(at: c.index)
            // An ungrouped connector already runs full height, so only two headers side by side need the gap.
            guard a != b, a != nil, b != nil else { continue }
            fillRect(CGRect(x: c.frame.minX - w / 2, y: y, width: w, height: hh), headerBreakColor(p, a, b), ctx)
        }
    }

    static func drawDividers(_ p: PatchPanel, _ l: PanelLayout, _ ctx: CGContext) {
        let look = p.look, h = p.heightMM
        ctx.setStrokeColor(look.dividerColor.cg)
        ctx.setLineCap(.butt)
        for c in l.cells.dropFirst() {
            let x = c.frame.minX
            let a = p.groupIndex(at: c.index - 1), b = p.groupIndex(at: c.index)
            if a != b {
                guard look.groupDividerMM > 0 else { continue }
                ctx.setLineWidth(look.groupDividerMM)
                ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: h))
                ctx.strokePath()
                continue
            }
            guard look.divider != .none, look.dividerMM > 0 else { continue }
            ctx.setLineWidth(look.dividerMM)
            let y0 = c.frame.minY, y1 = c.frame.maxY
            switch look.divider {
            case .line:
                ctx.move(to: CGPoint(x: x, y: y0)); ctx.addLine(to: CGPoint(x: x, y: y1))
            case .ticks:
                let t = (y1 - y0) * 0.2
                ctx.move(to: CGPoint(x: x, y: y0)); ctx.addLine(to: CGPoint(x: x, y: y0 + t))
                ctx.move(to: CGPoint(x: x, y: y1 - t)); ctx.addLine(to: CGPoint(x: x, y: y1))
            case .dashed:
                ctx.setLineDash(phase: 0, lengths: [0.8, 0.6])
                ctx.move(to: CGPoint(x: x, y: y0)); ctx.addLine(to: CGPoint(x: x, y: y1))
            case .none: break
            }
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
        }
    }
}
