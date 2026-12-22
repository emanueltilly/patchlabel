import AppKit
import LabelCore

/// The user's own looks and styles, shared by all projects.
final class Library: ObservableObject {
    static let shared = Library()

    private struct File: Codable { var looks: [LookPreset]; var elements: [ElementPreset] }

    @Published private(set) var looks: [LookPreset] = []
    @Published private(set) var elements: [ElementPreset] = []

    static var folder: URL {
        if let p = ProcessInfo.processInfo.environment["PATCHLABEL_LIBRARY"] { return URL(fileURLWithPath: p) }
        return URL.applicationSupportDirectory.appendingPathComponent("PatchLabel")
    }
    private var url: URL { Self.folder.appendingPathComponent("library.json") }

    private init() {
        guard let d = try? Data(contentsOf: url) else { return }
        if let f = try? JSONDecoder().decode(File.self, from: d) {
            looks = f.looks; elements = f.elements
        } else {
            // Never overwrite presets we could not read.
            try? FileManager.default.moveItem(at: url, to: url.appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970))"))
        }
    }

    func addLook(_ name: String, _ look: PanelLook) { looks.append(LookPreset(name: name, look: look)); save() }
    func addElement(_ name: String, _ s: StyleOverride) { elements.append(ElementPreset(name: name, style: s)); save() }
    func updateLook(_ id: String, _ look: PanelLook) {
        guard let i = looks.firstIndex(where: { $0.id == id }) else { return }
        looks[i].look = look; save()
    }
    func rename(_ id: String, _ name: String) {
        if let i = looks.firstIndex(where: { $0.id == id }) { looks[i].name = name }
        if let i = elements.firstIndex(where: { $0.id == id }) { elements[i].name = name }
        save()
    }
    func remove(_ id: String) { looks.removeAll { $0.id == id }; elements.removeAll { $0.id == id }; save() }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let e = JSONEncoder()
            e.outputFormatting = [.prettyPrinted, .sortedKeys]
            try e.encode(File(looks: looks, elements: elements)).write(to: url, options: .atomic)
        } catch { NSApp.presentError(error) }
    }
}

/// Scale correction, remembered for each printer.
final class Calibration: ObservableObject {
    static let shared = Calibration()
    static let pdf = "PDF file"
    private let key = "scaleCorrection"
    @Published private var values: [String: Double]

    private init() { values = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:] }

    subscript(printer: String) -> Double {
        get { values[printer] ?? 1 }
        set {
            values[printer] = abs(newValue - 1) < 1e-6 ? nil : newValue
            UserDefaults.standard.set(values, forKey: key)
        }
    }
}
