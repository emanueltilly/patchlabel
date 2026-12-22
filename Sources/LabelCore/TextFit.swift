import CoreText
import Foundation

/// Fits text into boxes. Fonts are always measured and drawn at 100 units and scaled,
/// so results are identical at every zoom level and on paper.
public enum TextFit {
    public struct Fitted: Equatable {
        public var lines: [String]
        /// Font size in mm (em size).
        public var size: Double
        /// Capital-letter height in mm.
        public var capMM: Double
    }

    private struct Key: Hashable { let text, font: String; let w, h: Double; let maxLines: Int }
    private static var cache: [Key: Fitted] = [:]
    private static var fonts: [String: CTFont] = [:]
    private static let lock = NSRecursiveLock()

    static func font(_ s: BoxStyle) -> CTFont {
        let n = s.font.postScriptName(bold: s.bold)
        lock.lock(); defer { lock.unlock() }
        if let f = fonts[n] { return f }
        let f = CTFontCreateWithName(n as CFString, 100, nil)
        fonts[n] = f
        return f
    }

    static func line(_ s: String, _ font: CTFont, _ color: CGColor? = nil) -> CTLine {
        var a: [CFString: Any] = [kCTFontAttributeName: font]
        if let color { a[kCTForegroundColorAttributeName] = color }
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, a as CFDictionary))
    }

    static func width(_ s: String, _ font: CTFont) -> Double {
        s.isEmpty ? 0 : CTLineGetTypographicBounds(line(s, font), nil, nil, nil) / 100
    }

    static let lineAdvance = 1.0
    /// Room for descenders and Å/Ä/Ö above capitals, split over both sides.
    static let slack = 0.24

    static func blockHeight(lines: Int, cap: Double) -> Double { cap + Double(lines - 1) * lineAdvance + slack }

    /// Break opportunities: after spaces, and after - / _ . :
    static func tokens(_ s: String) -> [String] {
        var out: [String] = [], cur = ""
        for ch in s {
            if ch == " " {
                if !cur.isEmpty { out.append(cur) }
                cur = ""
                out.append(" ")
            } else {
                cur.append(ch)
                if "-/_.:".contains(ch) { out.append(cur); cur = "" }
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    /// Largest text that fits `w` × `h` mm on at most `maxLines` lines without breaking words.
    public static func fit(_ text: String, style: BoxStyle, w: Double, h: Double, maxLines: Int = 3) -> Fitted {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let f = font(style)
        let cap = Double(CTFontGetCapHeight(f)) / 100
        guard !t.isEmpty, w > 0, h > 0 else { return Fitted(lines: [], size: 0, capMM: 0) }
        let key = Key(text: t, font: style.font.postScriptName(bold: style.bold), w: w, h: h, maxLines: maxLines)
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[key] { return hit }

        func finish(_ lines: [String]) -> Fitted {
            let widest = lines.map { width($0, f) }.max() ?? 0
            let s = min(h / blockHeight(lines: lines.count, cap: cap), widest > 0 ? w / widest : .infinity)
            return Fitted(lines: lines, size: s, capMM: s * cap)
        }

        var best = finish([t])
        let toks = tokens(t)
        if maxLines > 1, toks.count > 1 {
            let widths = toks.map { width($0, f) }
            for n in 2...maxLines {
                // Narrowest column that still wraps to n lines, found by bisection.
                func wrap(_ limit: Double) -> [String]? {
                    var lines: [String] = [], cur = "", curW = 0.0
                    for (tok, tw) in zip(toks, widths) {
                        if tok == " " {
                            if !cur.isEmpty { cur += " "; curW += tw }
                            continue
                        }
                        if tw > limit { return nil }
                        if curW + tw > limit, !cur.isEmpty {
                            lines.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""; curW = 0
                        }
                        cur += tok; curW += tw
                    }
                    if !cur.isEmpty { lines.append(cur.trimmingCharacters(in: .whitespaces)) }
                    return lines.count <= n ? lines : nil
                }
                var lo = 0.0, hi = widths.reduce(0, +) + 0.01
                for _ in 0..<18 {
                    let mid = (lo + hi) / 2
                    if wrap(mid) == nil { lo = mid } else { hi = mid }
                }
                if let l = wrap(hi) {
                    let c = finish(l)
                    // Extra lines must earn their place.
                    if c.size > best.size * 1.12 { best = c }
                }
            }
        }
        if cache.count > 8000 { cache.removeAll() }
        cache[key] = best
        return best
    }

    /// Draws `fitted` in a y-down, mm-scaled context, vertically centred on capital height.
    static func draw(_ fitted: Fitted, size: Double, style: BoxStyle, in rect: CGRect, _ ctx: CGContext) {
        guard !fitted.lines.isEmpty, size > 0 else { return }
        let f = font(style)
        let cap = Double(CTFontGetCapHeight(f)) / 100 * size
        let adv = lineAdvance * size
        let block = cap + Double(fitted.lines.count - 1) * adv
        ctx.saveGState()
        ctx.translateBy(x: rect.midX, y: rect.midY)
        var w = rect.width
        if style.vertical { ctx.rotate(by: -.pi / 2); w = rect.height }
        for (i, s) in fitted.lines.enumerated() {
            let l = line(s, f, style.text.cg)
            let lw = width(s, f) * size
            let x: Double
            switch style.align {
            case .left: x = -w / 2
            case .center: x = -lw / 2
            case .right: x = w / 2 - lw
            }
            ctx.saveGState()
            ctx.translateBy(x: x, y: -block / 2 + cap + Double(i) * adv)
            ctx.scaleBy(x: size / 100, y: -size / 100)
            ctx.textMatrix = .identity
            ctx.textPosition = .zero
            CTLineDraw(l, ctx)
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }
}
