import LabelCore
import SwiftUI

enum Theme {
    static let chrome = Color(red: 0.125, green: 0.14, blue: 0.153)
    static let side = Color(red: 0.16, green: 0.178, blue: 0.193)
    static let raised = Color(red: 0.22, green: 0.243, blue: 0.263)
    static let canvas = Color(red: 0.30, green: 0.33, blue: 0.355)
    static let line = Color(red: 0.29, green: 0.32, blue: 0.345)
    static let yellow = Color(red: 1, green: 0.82, blue: 0)
    static let select = Color(red: 0.0, green: 0.48, blue: 1)
    static let muted = Color(red: 0.72, green: 0.75, blue: 0.78)
    static func din(_ s: CGFloat) -> Font { .custom("DINAlternate-Bold", fixedSize: s) }
}

extension RGB {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
    init(_ c: Color) {
        let n = NSColor(c).usingColorSpace(.sRGB) ?? .black
        self.init(n.redComponent, n.greenComponent, n.blueComponent)
    }
}

struct PlateButton: ButtonStyle {
    enum Kind { case primary, normal }
    var kind = Kind.normal
    var wide = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 12).frame(height: 30)
            .frame(maxWidth: wide ? .infinity : nil)
            .foregroundStyle(kind == .primary ? Color.black : .white)
            .background(kind == .primary ? Theme.yellow : Theme.raised, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(kind == .primary ? .clear : Theme.line))
            .brightness(c.isPressed ? -0.12 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

/// A titled block in the inspector.
struct Section2<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Theme.din(16)).foregroundStyle(Theme.yellow)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.side)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }
}

struct Row<Content: View>: View {
    var label: String
    @ViewBuilder var content: Content
    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 13)).foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            content
        }
        .frame(minHeight: 26)
    }
}

/// Number entry that accepts comma or point, commits on Return, Tab or leaving the field.
struct NumberBox: View {
    var value: Double
    var unit = "mm"
    var range: ClosedRange<Double>
    var step = 1.0
    var digits = 2
    var width: CGFloat = 74
    var label = ""
    var commit: (Double) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 5) {
            TextField(label, text: $text)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 14, weight: .medium).monospacedDigit())
                .multilineTextAlignment(.trailing)
                .frame(width: width)
                .focused($focused)
                .onSubmit(apply)
                .accessibilityLabel(label)
            if !unit.isEmpty { Text(unit).font(.system(size: 13)).foregroundStyle(Theme.muted).frame(width: 24, alignment: .leading) }
            Stepper(label, onIncrement: { bump(step) }, onDecrement: { bump(-step) }).labelsHidden()
        }
        .onAppear { text = fmt(value, digits) }
        .onChange(of: value) { text = fmt(value, digits) }
        .onChange(of: focused) { if !focused { apply() } }
    }

    private func bump(_ d: Double) { set((parse(text) ?? value) + d) }
    private func apply() {
        // Unedited text may be a rounded version of the value; leave that alone.
        guard text != fmt(value, digits) else { return }
        if let v = parse(text) { set(v) } else { text = fmt(value, digits) }
    }
    private func set(_ v: Double) {
        let p = pow(10, Double(digits))
        let c = min(max((v * p).rounded() / p, range.lowerBound), range.upperBound)
        text = fmt(c, digits)
        if c != value { commit(c) }
    }
}

func parse(_ s: String) -> Double? {
    let t = s.lowercased().replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "mm", with: "").trimmingCharacters(in: .whitespaces)
    guard let v = Double(t), v.isFinite else { return nil }
    return v
}

/// Live drawing of a label.
struct LabelPicture: View {
    var panel: PatchPanel
    var range: Range<Int>?
    var body: some View {
        Canvas { ctx, size in
            let r = range ?? 0..<panel.count
            let w = panel.pitchMM * Double(r.count)
            let k = min(size.width / w, size.height / panel.heightMM)
            ctx.withCGContext { c in
                c.translateBy(x: (size.width - w * k) / 2, y: (size.height - panel.heightMM * k) / 2)
                c.scaleBy(x: k, y: k)
                LabelRenderer.draw(panel, range: r, in: c)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Bright swatches plus a custom colour well.
struct SwatchGrid: View {
    var selected: RGB?
    var pick: (RGB) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(26), spacing: 4), count: 9), alignment: .leading, spacing: 4) {
            ForEach(Presets.swatches, id: \.self) { c in
                Button { pick(c) } label: {
                    RoundedRectangle(cornerRadius: 4).fill(c.color)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.25)))
                        .overlay {
                            if c == selected { Image(systemName: "checkmark").font(.system(size: 12, weight: .black)).foregroundStyle(c.readableText.color) }
                        }
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help(c.hex)
                .accessibilityLabel("Colour \(c.hex)")
            }
        }
    }
}

struct ColorWell: View {
    var label: String
    var value: RGB
    var set: (RGB) -> Void
    var body: some View {
        ColorPicker(label, selection: Binding(get: { value.color }, set: { let c = RGB($0); if c.hex != value.hex { set(c) } }), supportsOpacity: false)
            .labelsHidden()
            .help(label)
    }
}
