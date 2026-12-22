import AppKit
import LabelCore

/// Reads paper sizes and unprintable edges from the installed printers, the same list the system print dialog uses.
@MainActor
enum PrinterPapers {
    private static var cache: [String: PaperChoices] = [:]
    static let pdf = PaperChoices(sizes: PaperSize.standard, custom: .init(width: 100...5000, height: 100...5000))

    /// Forget what was read, so printers that were added or changed show up.
    static func refresh() { cache = [:] }

    static func choices(for device: String) -> PaperChoices {
        if device == Calibration.pdf { return pdf }
        if let c = cache[device] { return c }
        let c = withPrinter(device, read)
        guard let c, !c.sizes.isEmpty else { return pdf }
        cache[device] = c
        return c
    }

    /// Selects exactly this driver paper, which size alone cannot do when a printer has several variants of A4.
    static func apply(_ paper: PaperSize, landscape: Bool, device: String, to info: NSPrintInfo) {
        info.orientation = .portrait
        let found: Bool? = withPrinter(device) { printer in
            var made: PMPaper?
            if paper.isCustom {
                var m = PMPaperMargins()
                m.top = paper.unprintable.top * pointsPerMM; m.left = paper.unprintable.left * pointsPerMM
                m.bottom = paper.unprintable.bottom * pointsPerMM; m.right = paper.unprintable.right * pointsPerMM
                PMPaperCreateCustom(printer, "PatchLabelCustom" as CFString, paper.title as CFString,
                                    paper.width * pointsPerMM, paper.height * pointsPerMM, &m, &made)
            }
            defer { if let made { PMRelease(PMObject(made)) } }
            guard let p = made ?? papers(printer).first(where: { ppdName($0) == paper.id }) else { return false }
            var format: PMPageFormat?
            guard PMCreatePageFormatWithPMPaper(&format, p) == noErr, let format else { return false }
            defer { PMRelease(PMObject(format)) }
            guard PMCopyPageFormat(format, OpaquePointer(info.pmPageFormat())) == noErr else { return false }
            // Not info.orientation: AppKit would turn a custom sheet that is wider than long.
            PMSetOrientation(OpaquePointer(info.pmPageFormat()), PMOrientation(landscape ? kPMLandscape : kPMPortrait), false)
            info.updateFromPMPageFormat()
            return true
        }
        if found != true {
            info.paperSize = NSSize(width: paper.width * pointsPerMM, height: paper.height * pointsPerMM)
            info.orientation = landscape ? .landscape : .portrait
        }
    }

    // MARK: Print core

    private static func withPrinter<T>(_ name: String, _ body: (PMPrinter) -> T) -> T? {
        var list: Unmanaged<CFArray>?
        guard PMServerCreatePrinterList(nil, &list) == noErr, let all = list?.takeRetainedValue() else { return nil }
        return withExtendedLifetime(all) {
            items(all).first { PMPrinterGetName($0)?.takeUnretainedValue() as String? == name }.map(body)
        }
    }

    private static func items(_ a: CFArray) -> [OpaquePointer] {
        (0..<CFArrayGetCount(a)).compactMap { CFArrayGetValueAtIndex(a, $0).map { OpaquePointer($0) } }
    }

    private static func papers(_ printer: PMPrinter) -> [PMPaper] {
        var list: Unmanaged<CFArray>?
        guard PMPrinterGetPaperList(printer, &list) == noErr, let a = list?.takeUnretainedValue() else { return [] }
        return items(a)
    }

    private static func ppdName(_ p: PMPaper) -> String? {
        var s: Unmanaged<CFString>?
        return PMPaperGetPPDPaperName(p, &s) == noErr ? s?.takeUnretainedValue() as String? : nil
    }

    private static func read(_ printer: PMPrinter) -> PaperChoices {
        // Drivers report 14.1731 or 14.1733 pt for 5 mm; hide that noise but never round a real edge down.
        func edge(_ pt: Double) -> Double { ((pt / pointsPerMM * 100 - 0.05).rounded(.up) / 100) }
        func mm(_ pt: Double) -> Double { (pt / pointsPerMM * 1000).rounded() / 1000 }
        let sizes: [PaperSize] = papers(printer).compactMap { p in
            var w = 0.0, h = 0.0, m = PMPaperMargins(), title: Unmanaged<CFString>?
            guard let id = ppdName(p), PMPaperGetWidth(p, &w) == noErr, PMPaperGetHeight(p, &h) == noErr, w > 0, h > 0,
                  PMPaperGetMargins(p, &m) == noErr else { return nil }
            PMPaperCreateLocalizedName(p, printer, &title)
            return PaperSize(id: id, title: title?.takeRetainedValue() as String? ?? id, width: mm(w), height: mm(h),
                             unprintable: PageMargins(top: edge(m.top), left: edge(m.left), bottom: edge(m.bottom), right: edge(m.right)))
        }
        return PaperChoices(sizes: sizes, custom: customLimits(printer))
    }

    /// Custom size limits are only in the driver's description file: "*ParamCustomPageSize Width: 1 points 595 2599".
    private static func customLimits(_ printer: PMPrinter) -> PaperChoices.Limits? {
        var ref: Unmanaged<CFURL>?
        guard PMPrinterCopyDescriptionURL(printer, "PMPPDDescriptionType" as CFString, &ref) == noErr,
              let url = ref?.takeRetainedValue() as URL?, let data = try? Data(contentsOf: url) else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        func range(_ key: String) -> ClosedRange<Double>? {
            for line in text.split(whereSeparator: \.isNewline) where line.hasPrefix("*ParamCustomPageSize \(key):") {
                let n = line.split(separator: " ").suffix(2).compactMap { Double($0) }
                // Whole millimetres inside the limits; more than 5 m is beyond what a PDF page can hold.
                guard n.count == 2 else { return nil }
                let lo = max((n[0] / pointsPerMM).rounded(.up), 100), hi = min((n[1] / pointsPerMM).rounded(.down), 5000)
                return lo < hi ? lo...hi : nil
            }
            return nil
        }
        guard let w = range("Width"), let h = range("Height") else { return nil }
        return .init(width: w, height: h)
    }
}
