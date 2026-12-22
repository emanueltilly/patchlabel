import Foundation

public struct Connector: Codable, Hashable {
    public var name: String
    public var style: StyleOverride?
    public init(name: String = "", style: StyleOverride? = nil) { self.name = name; self.style = style }
}

/// A shared label above `count` neighbouring connectors.
public struct ConnectorGroup: Codable, Hashable, Identifiable {
    public var id: UUID
    public var title: String
    public var start: Int
    public var count: Int
    public var style: StyleOverride?
    public init(id: UUID = UUID(), title: String, start: Int, count: Int, style: StyleOverride? = nil) {
        self.id = id; self.title = title; self.start = start; self.count = count; self.style = style
    }
    public var range: Range<Int> { start..<(start + count) }
}

public enum NumberPosition: String, Codable, CaseIterable, Identifiable {
    case off, top, left
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .off: "Off"
        case .top: "Above name"
        case .left: "Left of name"
        }
    }
}

public struct PatchPanel: Codable, Hashable, Identifiable {
    public static let connectorLimit = 1...96
    public static let widthLimit = 5.0...2000.0
    public static let heightLimit = 3.0...150.0

    public var id: UUID
    public var name: String
    public var widthMM: Double
    public var heightMM: Double
    public var connectors: [Connector]
    /// Never overlapping, sorted by `start`.
    public private(set) var groups: [ConnectorGroup]
    public var look: PanelLook
    public var numbers: NumberPosition
    public var firstNumber: Int
    public var padNumbers: Bool
    public var copies: Int
    public var printed: Bool

    public init(name: String, widthMM: Double, heightMM: Double, count: Int, look: PanelLook,
                numbers: NumberPosition = .off, firstNumber: Int = 1, padNumbers: Bool = false) {
        id = UUID(); self.name = name; self.widthMM = widthMM; self.heightMM = heightMM
        connectors = Array(repeating: Connector(), count: count)
        groups = []; self.look = look; self.numbers = numbers; self.firstNumber = firstNumber
        self.padNumbers = padNumbers; copies = 1; printed = true
    }

    public var count: Int { connectors.count }
    public var pitchMM: Double { widthMM / Double(max(count, 1)) }

    public func numberText(_ i: Int) -> String {
        let n = firstNumber + i
        guard padNumbers else { return String(n) }
        let digits = max(2, String(firstNumber + count - 1).count)
        return String(format: "%0\(digits)d", n)
    }

    public func groupIndex(at i: Int) -> Int? { groups.firstIndex { $0.range.contains(i) } }

    // MARK: Editing

    public mutating func setCount(_ n: Int) {
        let n = min(max(n, Self.connectorLimit.lowerBound), Self.connectorLimit.upperBound)
        if n > count { connectors += Array(repeating: Connector(), count: n - count) }
        if n < count { connectors.removeLast(count - n) }
        normaliseGroups()
    }

    private mutating func normaliseGroups() {
        groups = groups.compactMap {
            var g = $0
            let r = g.range.clamped(to: 0..<count)
            guard !r.isEmpty else { return nil }
            g.start = r.lowerBound; g.count = r.count
            return g
        }.sorted { $0.start < $1.start }
    }

    /// Frees `range` from existing groups, trimming them. A group cut in the middle keeps its larger side.
    private mutating func carve(_ range: Range<Int>, except id: UUID? = nil) {
        groups = groups.compactMap { g in
            guard g.id != id, g.range.overlaps(range) else { return g }
            let left = g.start..<max(g.start, range.lowerBound)
            let right = min(g.range.upperBound, range.upperBound)..<g.range.upperBound
            let keep = left.count >= right.count ? left : right
            guard !keep.isEmpty else { return nil }
            var g = g
            g.start = keep.lowerBound; g.count = keep.count
            return g
        }
    }

    @discardableResult
    public mutating func addGroup(_ range: Range<Int>, title: String, style: StyleOverride? = nil) -> UUID? {
        let r = range.clamped(to: 0..<count)
        guard !r.isEmpty else { return nil }
        carve(r)
        let g = ConnectorGroup(title: title, start: r.lowerBound, count: r.count, style: style)
        groups.append(g)
        normaliseGroups()
        return g.id
    }

    public mutating func resizeGroup(_ id: UUID, to range: Range<Int>) {
        let r = range.clamped(to: 0..<count)
        guard !r.isEmpty, groups.contains(where: { $0.id == id }) else { return }
        carve(r, except: id)
        if let i = groups.firstIndex(where: { $0.id == id }) { groups[i].start = r.lowerBound; groups[i].count = r.count }
        normaliseGroups()
    }

    public mutating func updateGroups(_ ids: Set<UUID>, _ body: (inout ConnectorGroup) -> Void) {
        for i in groups.indices where ids.contains(groups[i].id) {
            var g = groups[i]
            body(&g)
            g.id = groups[i].id; g.start = groups[i].start; g.count = groups[i].count
            groups[i] = g
        }
    }

    public mutating func removeGroups(_ ids: Set<UUID>) { groups.removeAll { ids.contains($0.id) } }

    /// Removes groups touching any of the given connectors.
    public mutating func ungroup(connectors sel: Set<Int>) {
        groups.removeAll { g in sel.contains { g.range.contains($0) } }
    }

    /// Splits the whole strip into equal groups.
    public mutating func groupEvery(_ n: Int, title: (Int) -> String) {
        guard n > 0 else { return }
        groups = stride(from: 0, to: count, by: n).enumerated().map { k, s in
            ConnectorGroup(title: title(k), start: s, count: min(n, count - s))
        }
    }

    public mutating func setNames(_ names: [String], from start: Int) {
        for (k, n) in names.enumerated() where connectors.indices.contains(start + k) {
            connectors[start + k].name = n
        }
    }

    public func duplicated(name: String? = nil) -> PatchPanel {
        var p = self
        p.id = UUID()
        p.groups = p.groups.map { var g = $0; g.id = UUID(); return g }
        if let name { p.name = name }
        return p
    }

    // MARK: Resolved styles

    public func headerStyle(_ gi: Int) -> BoxStyle { headerBase(gi).applying(groups[gi].style) }

    public func headerBase(_ gi: Int) -> BoxStyle {
        var s = look.header
        if look.paletteTarget == .groups, !look.palette.isEmpty {
            s.fill = look.palette[gi % look.palette.count]
            s.text = s.fill.readableText
        }
        return s
    }

    public func connectorStyle(_ i: Int) -> BoxStyle { connectorBase(i).applying(connectors[i].style) }

    /// The connector's style before its own overrides: look, palette and group tint.
    public func connectorBase(_ i: Int) -> BoxStyle {
        var s = look.connector
        if look.paletteTarget == .connectors, !look.palette.isEmpty {
            s.fill = look.palette[i % look.palette.count]
            s.text = s.fill.readableText
        }
        if look.tint != .none, let gi = groupIndex(at: i) {
            let c = headerStyle(gi).fill
            s.fill = look.tint == .full ? c : c.mixed(with: .white, 0.72)
            s.text = s.fill.readableText
        }
        return s
    }

    /// Applies a style so the result looks the same as `resolved`, storing only what differs from this panel's look.
    public mutating func applyResolved(_ resolved: BoxStyle, toConnector i: Int) {
        connectors[i].style = resolved.difference(from: connectorBase(i))
    }

    public mutating func applyResolved(_ resolved: BoxStyle, toGroups ids: Set<UUID>) {
        for i in groups.indices where ids.contains(groups[i].id) {
            groups[i].style = resolved.difference(from: headerBase(i))
        }
    }
}

// MARK: - Clipboard payloads

public struct ConnectorClip: Codable, Equatable {
    public struct Item: Codable, Equatable {
        public var name: String
        public var style: BoxStyle
    }
    public struct GroupItem: Codable, Equatable {
        public var title: String
        public var offset: Int
        public var count: Int
        public var style: BoxStyle
    }
    public var items: [Item]
    public var groups: [GroupItem]
}

extension PatchPanel {
    public func copyConnectors(_ sel: Set<Int>) -> ConnectorClip {
        let idx = sel.filter { connectors.indices.contains($0) }.sorted()
        let items = idx.map { ConnectorClip.Item(name: connectors[$0].name, style: connectorStyle($0)) }
        var gs: [ConnectorClip.GroupItem] = []
        // Groups travel along only when copied whole.
        for (gi, g) in groups.enumerated() where g.range.allSatisfy(sel.contains) {
            if let off = idx.firstIndex(of: g.start) {
                gs.append(.init(title: g.title, offset: off, count: g.count, style: headerStyle(gi)))
            }
        }
        return ConnectorClip(items: items, groups: gs)
    }

    /// Pastes from the first selected connector onwards. A larger selection is filled by repeating the clip.
    /// Returns the connectors that changed.
    @discardableResult
    public mutating func paste(_ clip: ConnectorClip, at sel: Set<Int>) -> Set<Int> {
        guard !clip.items.isEmpty else { return [] }
        let targets = pasteTargets(clipCount: clip.items.count, sel)
        if let first = targets.first, targets == Array(first..<(first + targets.count)) {
            var base = first
            while base < first + targets.count {
                for g in clip.groups where base + g.offset < first + targets.count {
                    let end = min(base + g.offset + g.count, first + targets.count)
                    if let id = addGroup((base + g.offset)..<end, title: g.title) {
                        applyResolved(g.style, toGroups: [id])
                    }
                }
                base += clip.items.count
            }
        }
        for (k, t) in targets.enumerated() {
            let item = clip.items[k % clip.items.count]
            connectors[t].name = item.name
            applyResolved(item.style, toConnector: t)
        }
        return Set(targets)
    }

    public func pasteTargets(clipCount: Int, _ sel: Set<Int>) -> [Int] {
        let s = sel.filter { connectors.indices.contains($0) }.sorted()
        guard let first = s.first else { return Array(0..<min(clipCount, count)) }
        if s.count > clipCount { return s }
        return Array(first..<min(first + clipCount, count))
    }
}

// MARK: - Project

/// Distances from the paper edges in mm.
public struct PageMargins: Codable, Hashable {
    public var top, left, bottom, right: Double
    public init(top: Double, left: Double, bottom: Double, right: Double) {
        self.top = top; self.left = left; self.bottom = bottom; self.right = right
    }
    public init(_ all: Double) { self.init(top: all, left: all, bottom: all, right: all) }
    public func atLeast(_ m: PageMargins) -> PageMargins {
        PageMargins(top: max(top, m.top), left: max(left, m.left), bottom: max(bottom, m.bottom), right: max(right, m.right))
    }
}

/// A paper size, normally as reported by the printer driver.
public struct PaperSize: Codable, Hashable, Identifiable {
    public static let customID = "Custom"
    /// The driver's own name for the size, such as "A0".
    public var id: String
    public var title: String
    /// Portrait size in mm.
    public var width, height: Double
    /// Edges the printer cannot print on, for the portrait sheet.
    public var unprintable: PageMargins

    public init(id: String, title: String, width: Double, height: Double, unprintable: PageMargins = PageMargins(0)) {
        self.id = id; self.title = title; self.width = width; self.height = height; self.unprintable = unprintable
    }

    public static let a4 = PaperSize(id: "A4", title: "A4", width: 210, height: 297)
    /// Sizes offered for PDF files, where there is no printer to ask.
    public static let standard = [
        PaperSize(id: "A0", title: "A0", width: 841, height: 1189), PaperSize(id: "A1", title: "A1", width: 594, height: 841),
        PaperSize(id: "A2", title: "A2", width: 420, height: 594), PaperSize(id: "A3", title: "A3", width: 297, height: 420), a4,
        PaperSize(id: "Letter", title: "US Letter", width: 215.9, height: 279.4),
        PaperSize(id: "Legal", title: "US Legal", width: 215.9, height: 355.6),
        PaperSize(id: "Tabloid", title: "US Tabloid", width: 279.4, height: 431.8),
    ]

    public var isCustom: Bool { id == Self.customID }
    /// "841 × 1189 mm"
    public var dimensions: String { "\(fmt(width, 0)) × \(fmt(height, 0)) mm" }
    /// Unprintable edges of the page as oriented. Which way a sheet is turned depends on the driver, so landscape takes the larger edge.
    public func unprintable(landscape: Bool) -> PageMargins {
        guard landscape else { return unprintable }
        let x = max(unprintable.top, unprintable.bottom), y = max(unprintable.left, unprintable.right)
        return PageMargins(top: y, left: x, bottom: y, right: x)
    }
    public func sameSize(as o: PaperSize) -> Bool { abs(width - o.width) < 1.5 && abs(height - o.height) < 1.5 }
}

/// What a printer can take.
public struct PaperChoices {
    public struct Limits { public var width, height: ClosedRange<Double>
        public init(width: ClosedRange<Double>, height: ClosedRange<Double>) { self.width = width; self.height = height }
    }
    public var sizes: [PaperSize]
    /// Limits for sizes typed by the user, or nil if the printer takes only fixed sizes.
    public var custom: Limits?
    public init(sizes: [PaperSize], custom: Limits?) { self.sizes = sizes; self.custom = custom }

    /// A0, A1, A2 … largest first.
    public var isoA: [PaperSize] {
        sizes.filter { $0.title.range(of: #"^A\d+$"#, options: .regularExpression) != nil }.sorted { $0.width > $1.width }
    }
    public var others: [PaperSize] { let a = Set(isoA.map(\.id)); return sizes.filter { !a.contains($0.id) } }

    /// Free size with the edges this printer normally needs.
    public func customSize(_ w: Double, _ h: Double) -> PaperSize? {
        guard let custom else { return nil }
        let edges = (sizes.first { $0.id == "A4" } ?? sizes.first)?.unprintable ?? PageMargins(0)
        return PaperSize(id: PaperSize.customID, title: "Custom size", width: min(max(w, custom.width.lowerBound), custom.width.upperBound),
                         height: min(max(h, custom.height.lowerBound), custom.height.upperBound), unprintable: edges)
    }

    /// This printer's version of a paper chosen earlier, possibly for another printer.
    public func resolve(_ p: PaperSize) -> PaperSize {
        if p.isCustom, let c = customSize(p.width, p.height), c.sameSize(as: p) { return c }
        let same = sizes.filter { $0.sameSize(as: p) }
        return same.first { $0.id == p.id } ?? same.first ?? sizes.first { $0.id == "A4" } ?? sizes.first ?? p
    }
}

public enum PageOrientation: String, Codable, CaseIterable, Identifiable {
    case auto, portrait, landscape
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
}

public enum CutMarks: String, Codable, CaseIterable, Identifiable {
    case corners, outline, none
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .corners: "Corner marks"
        case .outline: "Outline"
        case .none: "None"
        }
    }
}

public struct PrintSettings: Codable, Hashable {
    public static let minimumGap = 10.0
    public var paper: PaperSize = .a4
    public var orientation: PageOrientation = .auto
    public var gapMM: Double = 10
    /// Margins of the page as oriented. The printer's unprintable edges are always kept free as well.
    public var margins = PageMargins(10)
    public var cutMarks: CutMarks = .corners
    public var captions = true
    public init() {}

    private enum CodingKeys: String, CodingKey { case paper, orientation, gapMM, margins, cutMarks, captions }
    private enum OldKeys: String, CodingKey { case paper, marginMM }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), old = try decoder.container(keyedBy: OldKeys.self)
        orientation = try c.decode(PageOrientation.self, forKey: .orientation)
        gapMM = try c.decode(Double.self, forKey: .gapMM)
        cutMarks = try c.decode(CutMarks.self, forKey: .cutMarks)
        captions = try c.decode(Bool.self, forKey: .captions)
        // Version 1 stored a name such as "a4" and one margin for all sides.
        if let name = try? old.decode(String.self, forKey: .paper) {
            paper = PaperSize.standard.first { $0.id.lowercased() == name } ?? .a4
        } else { paper = try c.decode(PaperSize.self, forKey: .paper) }
        if let m = try old.decodeIfPresent(Double.self, forKey: .marginMM) { margins = PageMargins(m) }
        else { margins = try c.decode(PageMargins.self, forKey: .margins) }
    }
}

public struct Project: Codable, Hashable {
    public static let currentVersion = 2
    public var version = Project.currentVersion
    public var panels: [PatchPanel]
    public var print = PrintSettings()
    public init(panels: [PatchPanel] = []) { self.panels = panels }

    public enum FileError: LocalizedError {
        case newer(Int)
        public var errorDescription: String? {
            switch self {
            case .newer: "This project was saved by a newer version of PatchLabel."
            }
        }
        public var recoverySuggestion: String? { "Update PatchLabel to open it." }
    }

    public init(data: Data) throws {
        struct Header: Decodable { var version: Int }
        let d = JSONDecoder()
        let v = try d.decode(Header.self, from: data).version
        guard v <= Self.currentVersion else { throw FileError.newer(v) }
        self = try d.decode(Project.self, from: data)
        version = Self.currentVersion
    }

    public func fileData() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(self)
    }

    public func uniqueName(_ base: String) -> String {
        let names = Set(panels.map(\.name))
        guard names.contains(base) else { return base }
        var stem = base
        if let r = base.range(of: #" \d+$"#, options: .regularExpression) { stem = String(base[..<r.lowerBound]) }
        var n = 2
        while names.contains("\(stem) \(n)") { n += 1 }
        return "\(stem) \(n)"
    }
}

// MARK: - Name patterns

public enum NamePattern {
    /// Expands "SRV-{01}" style patterns. The number inside braces sets the first value and zero padding;
    /// letters count too: "{A}" gives A, B, C … Text without braces is repeated.
    public static func expand(_ pattern: String, count: Int) -> [String] {
        let re = try! NSRegularExpression(pattern: #"\{(\d+|[A-Za-z])\}"#)
        let ns = pattern as NSString
        let matches = re.matches(in: pattern, range: NSRange(location: 0, length: ns.length))
        return (0..<max(count, 0)).map { i in
            var out = "", last = 0
            for m in matches {
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                let tok = ns.substring(with: m.range(at: 1))
                if let n = Int(tok) {
                    let v = String(n &+ i)
                    out += String(repeating: "0", count: max(0, tok.count - v.count)) + v
                } else {
                    let upper = tok.uppercased() == tok
                    let start = Int(tok.uppercased().unicodeScalars.first!.value) - 65
                    let s = letters(start + i)
                    out += upper ? s : s.lowercased()
                }
                last = m.range.location + m.range.length
            }
            return out + ns.substring(from: last)
        }
    }

    /// 0 → A, 25 → Z, 26 → AA
    static func letters(_ n: Int) -> String {
        var n = n, s = ""
        repeat {
            s = String(UnicodeScalar(UInt8(65 + n % 26))) + s
            n = n / 26 - 1
        } while n >= 0
        return s
    }

    /// Splits pasted text (spreadsheet cells, lines) into names.
    public static func split(_ text: String) -> [String] {
        var t = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        while t.hasSuffix("\n") { t.removeLast() }
        return t.components(separatedBy: CharacterSet(charactersIn: "\n\t"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
