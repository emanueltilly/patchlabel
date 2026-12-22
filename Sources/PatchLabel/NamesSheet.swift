import LabelCore
import SwiftUI

/// All names as plain lines: type, paste from a spreadsheet, or fill a numbered series.
struct NamesSheet: View {
    var store: ProjectStore
    var panel: PatchPanel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var pattern = "SRV-{01}"
    @State private var from = 1
    @State private var to = 1

    private var preview: PatchPanel { var p = panel; apply(&p); return p }

    private var lines: [String] {
        text.components(separatedBy: CharacterSet(charactersIn: "\n\t")).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private func apply(_ p: inout PatchPanel) {
        let l = lines
        for i in 0..<p.count { p.connectors[i].name = i < l.count ? l[i] : "" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Connector names").font(Theme.din(24))
            StripOverview(panel: preview, selected: [])
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("One name per line. Paste a column from a spreadsheet if you have one.").font(.system(size: 13)).foregroundStyle(Theme.muted)
                    ScrollView {
                        HStack(alignment: .top, spacing: 6) {
                            VStack(alignment: .trailing, spacing: 0) {
                                ForEach(0..<panel.count, id: \.self) { i in
                                    Text(panel.numberText(i)).frame(height: 20).foregroundStyle(Theme.yellow)
                                }
                            }
                            .font(.system(size: 14, weight: .bold).monospacedDigit()).padding(.leading, 8).padding(.top, 2)
                            LineEditor(text: $text).frame(height: CGFloat(max(lines.count, panel.count)) * 20 + 8)
                        }
                        .padding(.vertical, 6)
                    }
                    .background(Theme.chrome).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
                    if lines.count > panel.count {
                        Label("\(lines.count - panel.count) more lines than connectors. The extra lines are ignored.", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 12.5)).foregroundStyle(Theme.yellow)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Fill a series").font(Theme.din(16)).foregroundStyle(Theme.yellow)
                    TextField("Pattern", text: $pattern).textFieldStyle(.roundedBorder).font(.system(size: 14))
                    Text("{01} counts 01, 02, 03\n{5} counts 5, 6, 7\n{A} counts A, B, C").font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                    Row(label: "From connector") {
                        NumberBox(value: Double(from), unit: "", range: 1...Double(panel.count), digits: 0, width: 46, label: "From connector") { from = Int($0); to = max(to, from) }
                    }
                    Row(label: "To connector") {
                        NumberBox(value: Double(to), unit: "", range: 1...Double(panel.count), digits: 0, width: 46, label: "To connector") { to = Int($0); from = min(from, to) }
                    }
                    Text(NamePattern.expand(pattern, count: min(3, to - from + 1)).joined(separator: ", ") + (to - from > 2 ? " …" : ""))
                        .font(.system(size: 13, weight: .semibold)).lineLimit(2)
                    Button("Fill names", action: fill).buttonStyle(PlateButton(wide: true))
                    Button("Clear all names") { text = "" }.buttonStyle(PlateButton(wide: true))
                }
                .frame(width: 230)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(PlateButton()).keyboardShortcut(.cancelAction)
                Button("Use these names") {
                    store.editActive("Edit Names") { apply(&$0) }
                    dismiss()
                }.buttonStyle(PlateButton(kind: .primary)).keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(20)
        .frame(width: 780, height: 620)
        .background(Theme.side).foregroundStyle(.white).preferredColorScheme(.dark)
        .onAppear {
            text = panel.connectors.map(\.name).joined(separator: "\n")
            from = (store.ports.min() ?? 0) + 1
            to = store.ports.count > 1 ? store.ports.max()! + 1 : panel.count
        }
    }

    private func fill() {
        var l = lines
        while l.count < panel.count { l.append("") }
        for (k, n) in NamePattern.expand(pattern, count: to - from + 1).enumerated() { l[from - 1 + k] = n }
        text = l.joined(separator: "\n")
    }
}

/// Plain text view with a fixed 20 pt line height so lines match the numbers beside them.
struct LineEditor: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: LineEditor
        init(_ p: LineEditor) { parent = p }
        func textDidChange(_ n: Notification) { if let t = n.object as? NSTextView { parent.text = t.string } }
    }

    static let attributes: [NSAttributedString.Key: Any] = {
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = 20; p.maximumLineHeight = 20
        return [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor.white, .paragraphStyle: p]
    }()

    func makeNSView(context: Context) -> NSTextView {
        let t = NSTextView()
        t.delegate = context.coordinator
        t.isRichText = false
        t.allowsUndo = true
        t.drawsBackground = false
        t.insertionPointColor = .white
        t.textContainerInset = .zero
        t.isVerticallyResizable = false
        t.isAutomaticDashSubstitutionEnabled = false
        t.isAutomaticQuoteSubstitutionEnabled = false
        t.isAutomaticSpellingCorrectionEnabled = false
        t.isContinuousSpellCheckingEnabled = false
        t.typingAttributes = Self.attributes
        t.defaultParagraphStyle = Self.attributes[.paragraphStyle] as? NSParagraphStyle
        // Long names scroll out of view rather than wrapping, which would break the numbering.
        t.textContainer?.widthTracksTextView = false
        t.textContainer?.size = NSSize(width: 10_000, height: CGFloat.greatestFiniteMagnitude)
        t.setAccessibilityLabel("Connector names, one per line")
        DispatchQueue.main.async { t.window?.makeFirstResponder(t) }
        return t
    }

    func sizeThatFits(_ p: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
        CGSize(width: p.width ?? 300, height: p.height ?? 300)
    }

    func updateNSView(_ t: NSTextView, context: Context) {
        context.coordinator.parent = self
        guard t.string != text else { return }
        t.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: Self.attributes))
        t.typingAttributes = Self.attributes
    }
}
