// Draws the app icon: icon.swift <output.iconset>
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let ink = NSColor(srgbRed: 0.07, green: 0.08, blue: 0.09, alpha: 1), yellow = NSColor(srgbRed: 1, green: 0.82, blue: 0, alpha: 1)
    let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSColor(srgbRed: 0.2, green: 0.225, blue: 0.245, alpha: 1).setFill(); plate.fill()
    plate.addClip()
    yellow.setFill(); NSRect(x: 100, y: 520, width: 824, height: 290).fill()
    ink.setFill(); NSRect(x: 100, y: 690, width: 824, height: 120).fill()
    NSRect(x: 503, y: 520, width: 18, height: 170).fill()
    let p = NSMutableParagraphStyle(); p.alignment = .center
    func text(_ s: String, _ size: CGFloat, _ col: NSColor, _ r: NSRect) {
        (s as NSString).draw(in: r, withAttributes: [.font: NSFont(name: "DINAlternate-Bold", size: size)!, .foregroundColor: col, .paragraphStyle: p])
    }
    text("RACK A1", 100, yellow, NSRect(x: 100, y: 692, width: 824, height: 116))
    text("01", 160, ink, NSRect(x: 100, y: 515, width: 410, height: 180))
    text("02", 160, ink, NSRect(x: 514, y: 515, width: 410, height: 180))
    for x in [307.0, 717.0] {
        ink.setFill()
        NSRect(x: x - 125, y: 290, width: 250, height: 160).fill()
        NSRect(x: x - 80, y: 240, width: 160, height: 60).fill()
        NSRect(x: x - 42, y: 200, width: 84, height: 60).fill()
        yellow.setFill()
        for i in 0..<8 { NSRect(x: x - 96 + Double(i) * 26, y: 390, width: 11, height: 60).fill() }
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
    try! draw(s).write(to: out.appendingPathComponent("icon_\(s)x\(s).png"))
    try! draw(s * 2).write(to: out.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
