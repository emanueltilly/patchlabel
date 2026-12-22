import CoreGraphics
import Foundation

// MARK: - Colour

/// Opaque sRGB colour, stored in files as "#RRGGBB".
public struct RGB: Hashable, Codable, ExpressibleByStringLiteral {
    public var r, g, b: Double

    public init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = min(max(r, 0), 1); self.g = min(max(g, 0), 1); self.b = min(max(b, 0), 1)
    }

    public init?(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(Double(v >> 16 & 255) / 255, Double(v >> 8 & 255) / 255, Double(v & 255) / 255)
    }

    public init(stringLiteral value: String) {
        guard let c = RGB(hex: value) else { preconditionFailure("Bad colour literal \(value)") }
        self = c
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let v = RGB(hex: s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Bad colour \(s)")
        }
        self = v
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(hex)
    }

    public var hex: String {
        String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    public var cg: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    /// WCAG relative luminance.
    public var luminance: Double {
        func f(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
    }

    public func contrast(with o: RGB) -> Double {
        let a = luminance, b = o.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Near-black or white, whichever reads best on this colour.
    public var readableText: RGB {
        contrast(with: .ink) >= contrast(with: .white) ? .ink : .white
    }

    public func mixed(with o: RGB, _ t: Double) -> RGB {
        RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t)
    }

    public static let white: RGB = "#FFFFFF"
    public static let ink: RGB = "#111111"
}

// MARK: - Fonts & patterns

public enum LabelFont: String, Codable, CaseIterable, Identifiable {
    case din, dinCondensed, helvetica, helveticaCondensed, narrow, avenir, futura, impact, rounded, verdana, mono
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .din: "Industrial (DIN)"
        case .dinCondensed: "Industrial Condensed"
        case .helvetica: "Helvetica"
        case .helveticaCondensed: "Helvetica Condensed"
        case .narrow: "Arial Narrow"
        case .avenir: "Avenir Condensed"
        case .futura: "Futura Condensed"
        case .impact: "Impact"
        case .rounded: "Rounded"
        case .verdana: "Verdana"
        case .mono: "Monospace"
        }
    }

    public func postScriptName(bold: Bool) -> String {
        switch self {
        case .din: "DINAlternate-Bold"
        case .dinCondensed: "DINCondensed-Bold"
        case .helvetica: bold ? "HelveticaNeue-Bold" : "HelveticaNeue-Medium"
        case .helveticaCondensed: bold ? "HelveticaNeue-CondensedBlack" : "HelveticaNeue-CondensedBold"
        case .narrow: bold ? "ArialNarrow-Bold" : "ArialNarrow"
        case .avenir: bold ? "AvenirNextCondensed-Heavy" : "AvenirNextCondensed-Medium"
        case .futura: bold ? "Futura-CondensedExtraBold" : "Futura-CondensedMedium"
        case .impact: "Impact"
        case .rounded: "ArialRoundedMTBold"
        case .verdana: bold ? "Verdana-Bold" : "Verdana"
        case .mono: bold ? "Menlo-Bold" : "Menlo-Regular"
        }
    }

    /// Fonts that only come in one weight.
    public var hasWeights: Bool {
        switch self {
        case .din, .dinCondensed, .impact, .rounded: false
        default: true
        }
    }
}

public enum LabelPattern: String, Codable, CaseIterable, Identifiable {
    case none, hazardEnds, hazardBand, barBottom, barTop, barLeft, hatch, frame
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: "Solid"
        case .hazardEnds: "Hazard ends"
        case .hazardBand: "Hazard band"
        case .barBottom: "Bottom bar"
        case .barTop: "Top bar"
        case .barLeft: "Side bar"
        case .hatch: "Hatched"
        case .frame: "Inset frame"
        }
    }
}

public enum LabelAlign: String, Codable, CaseIterable, Identifiable {
    case left, center, right
    public var id: String { rawValue }
}

// MARK: - Box style

/// The complete look of one cell: a connector or a group header.
public struct BoxStyle: Codable, Hashable {
    public var fill: RGB
    public var text: RGB
    public var font: LabelFont
    public var bold: Bool
    public var uppercase: Bool
    public var vertical: Bool
    public var align: LabelAlign
    /// Capital-letter height in mm. 0 means "as large as fits".
    public var letterMM: Double
    public var pattern: LabelPattern
    public var patternColor: RGB

    public init(fill: RGB, text: RGB? = nil, font: LabelFont = .din, bold: Bool = true, uppercase: Bool = true,
                vertical: Bool = false, align: LabelAlign = .center, letterMM: Double = 0,
                pattern: LabelPattern = .none, patternColor: RGB = .ink) {
        self.fill = fill; self.text = text ?? fill.readableText; self.font = font; self.bold = bold
        self.uppercase = uppercase; self.vertical = vertical; self.align = align; self.letterMM = letterMM
        self.pattern = pattern; self.patternColor = patternColor
    }

    public func applying(_ o: StyleOverride?) -> BoxStyle {
        guard let o else { return self }
        var s = self
        if let v = o.fill {
            s.fill = v
            // Keep text legible when only the background was changed.
            if o.text == nil, v.contrast(with: s.text) < 4.5 { s.text = v.readableText }
        }
        if let v = o.text { s.text = v }
        if let v = o.font { s.font = v }
        if let v = o.bold { s.bold = v }
        if let v = o.uppercase { s.uppercase = v }
        if let v = o.vertical { s.vertical = v }
        if let v = o.align { s.align = v }
        if let v = o.letterMM { s.letterMM = v }
        if let v = o.pattern { s.pattern = v }
        if let v = o.patternColor { s.patternColor = v }
        return s
    }

    /// The smallest override that turns `base` into this style.
    public func difference(from base: BoxStyle) -> StyleOverride? {
        var o = StyleOverride()
        if fill != base.fill { o.fill = fill }
        if text != base.applying(o).text { o.text = text }
        if font != base.font { o.font = font }
        if bold != base.bold { o.bold = bold }
        if uppercase != base.uppercase { o.uppercase = uppercase }
        if vertical != base.vertical { o.vertical = vertical }
        if align != base.align { o.align = align }
        if letterMM != base.letterMM { o.letterMM = letterMM }
        if pattern != base.pattern { o.pattern = pattern }
        if patternColor != base.patternColor { o.patternColor = patternColor }
        return o.isEmpty ? nil : o
    }
}

/// Partial style laid on top of a panel's look. nil fields follow the look.
public struct StyleOverride: Codable, Hashable {
    public var fill: RGB?
    public var text: RGB?
    public var font: LabelFont?
    public var bold: Bool?
    public var uppercase: Bool?
    public var vertical: Bool?
    public var align: LabelAlign?
    public var letterMM: Double?
    public var pattern: LabelPattern?
    public var patternColor: RGB?

    public init(fill: RGB? = nil, text: RGB? = nil, font: LabelFont? = nil, bold: Bool? = nil,
                uppercase: Bool? = nil, vertical: Bool? = nil, align: LabelAlign? = nil, letterMM: Double? = nil,
                pattern: LabelPattern? = nil, patternColor: RGB? = nil) {
        self.fill = fill; self.text = text; self.font = font; self.bold = bold; self.uppercase = uppercase
        self.vertical = vertical; self.align = align; self.letterMM = letterMM
        self.pattern = pattern; self.patternColor = patternColor
    }

    public var isEmpty: Bool { self == StyleOverride() }

    /// Later edits win. A new fill without a text colour drops the old text colour so contrast is re-evaluated.
    public func merging(_ o: StyleOverride) -> StyleOverride {
        var s = self
        if let v = o.fill { s.fill = v; if o.text == nil { s.text = nil } }
        if let v = o.text { s.text = v }
        if let v = o.font { s.font = v }
        if let v = o.bold { s.bold = v }
        if let v = o.uppercase { s.uppercase = v }
        if let v = o.vertical { s.vertical = v }
        if let v = o.align { s.align = v }
        if let v = o.letterMM { s.letterMM = v }
        if let v = o.pattern { s.pattern = v }
        if let v = o.patternColor { s.patternColor = v }
        return s
    }
}

// MARK: - Panel look

public enum DividerKind: String, Codable, CaseIterable, Identifiable {
    case line, ticks, dashed, none
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .line: "Line"
        case .ticks: "Ticks"
        case .dashed: "Dashed"
        case .none: "None"
        }
    }
}

public enum PaletteTarget: String, Codable, CaseIterable, Identifiable {
    case none, groups, connectors
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: "Off"
        case .groups: "Each group"
        case .connectors: "Each connector"
        }
    }
}

public enum GroupTint: String, Codable, CaseIterable, Identifiable {
    case none, light, full
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: "Off"
        case .light: "Light"
        case .full: "Full"
        }
    }
}

/// Everything visual about a panel. Presets are looks.
public struct PanelLook: Codable, Hashable {
    public var connector: BoxStyle
    public var header: BoxStyle
    /// Share of label height used by group headers.
    public var headerShare: Double
    public var headerAtBottom: Bool
    public var divider: DividerKind
    public var dividerMM: Double
    public var dividerColor: RGB
    public var groupDividerMM: Double
    public var borderMM: Double
    public var borderColor: RGB
    public var palette: [RGB]
    public var paletteTarget: PaletteTarget
    /// Lets connectors pick up the colour of the group above them.
    public var tint: GroupTint
    /// Keeps automatic text the same size across connectors.
    public var matchSizes: Bool

    public init(connector: BoxStyle, header: BoxStyle, headerShare: Double = 0.36, headerAtBottom: Bool = false,
                divider: DividerKind = .line, dividerMM: Double = 0.25, dividerColor: RGB = .ink,
                groupDividerMM: Double = 0.6, borderMM: Double = 0.4, borderColor: RGB? = nil,
                palette: [RGB] = [], paletteTarget: PaletteTarget = .none, tint: GroupTint = .none,
                matchSizes: Bool = true) {
        self.connector = connector; self.header = header; self.headerShare = headerShare
        self.headerAtBottom = headerAtBottom; self.divider = divider; self.dividerMM = dividerMM
        self.dividerColor = dividerColor; self.groupDividerMM = groupDividerMM; self.borderMM = borderMM
        self.borderColor = borderColor ?? dividerColor; self.palette = palette
        self.paletteTarget = paletteTarget; self.tint = tint; self.matchSizes = matchSizes
    }
}

public struct LookPreset: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var look: PanelLook
    public init(id: String = UUID().uuidString, name: String, look: PanelLook) {
        self.id = id; self.name = name; self.look = look
    }
}

/// A one-click style for connectors or group headers.
public struct ElementPreset: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var style: StyleOverride
    public init(id: String = UUID().uuidString, name: String, style: StyleOverride) {
        self.id = id; self.name = name; self.style = style
    }
}
