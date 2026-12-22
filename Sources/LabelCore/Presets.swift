import Foundation

public enum Presets {
    public struct LookSection: Identifiable {
        public var title: String
        public var looks: [LookPreset]
        public var id: String { title }
    }

    private static func p(_ name: String, _ look: PanelLook) -> LookPreset {
        LookPreset(id: "builtin." + name.lowercased().replacingOccurrences(of: " ", with: "-"), name: name, look: look)
    }

    static let zoneColors: [RGB] = ["#FFD100", "#0072CE", "#FF6A13", "#00A651", "#E4002B", "#8E3AB5", "#00A9CE", "#8A8D8F"]
    /// TIA-598 fibre colour order.
    public static let fibre: [RGB] = ["#0072CE", "#FF7F1F", "#00A651", "#8B5A2B", "#8A9BA8", "#FFFFFF",
                                      "#E4002B", "#111111", "#FFE100", "#7A3DB8", "#FF9EB5", "#5FD9E0"]

    public static let defaultLook = safety[0].look

    static let safety: [LookPreset] = [
        p("Safety Yellow", PanelLook(connector: BoxStyle(fill: "#FFD100"), header: BoxStyle(fill: .ink, text: "#FFD100"))),
        p("Hazard Stripe", PanelLook(connector: BoxStyle(fill: "#FFD100"),
                                     header: BoxStyle(fill: "#FFD100", text: .ink, pattern: .hazardEnds, patternColor: .ink),
                                     headerShare: 0.4, groupDividerMM: 1, borderMM: 0.7)),
        p("Signal Orange", PanelLook(connector: BoxStyle(fill: "#FF6A13", text: .ink), header: BoxStyle(fill: .ink, text: "#FF8A3D"))),
        p("Alarm Red", PanelLook(connector: BoxStyle(fill: "#D8001F", text: .white), header: BoxStyle(fill: .white, text: "#D8001F"),
                                 dividerColor: .white, borderColor: "#D8001F")),
        p("Mandatory Blue", PanelLook(connector: BoxStyle(fill: "#0057B8", text: .white), header: BoxStyle(fill: .white, text: "#0057B8"),
                                      dividerColor: .white, borderColor: "#0057B8")),
        p("Safe Green", PanelLook(connector: BoxStyle(fill: "#007A3D", text: .white), header: BoxStyle(fill: .white, text: "#007A3D"),
                                  dividerColor: .white, borderColor: "#007A3D")),
        p("Hi-Vis Lime", PanelLook(connector: BoxStyle(fill: "#CCFF00"), header: BoxStyle(fill: .ink, text: "#CCFF00"))),
        p("Caution Band", PanelLook(connector: BoxStyle(fill: "#FFD100", pattern: .hazardBand, patternColor: .ink),
                                    header: BoxStyle(fill: .ink, text: "#FFD100"), divider: .line)),
        p("Danger Tape", PanelLook(connector: BoxStyle(fill: .white, text: "#C4001A", pattern: .hazardBand, patternColor: "#C4001A"),
            header: BoxStyle(fill: "#C4001A", text: .white), dividerColor: "#C4001A")),
        p("Radiation", PanelLook(connector: BoxStyle(fill: "#FFD100", text: "#7A0F6B"),
            header: BoxStyle(fill: "#7A0F6B", text: "#FFD100"), dividerColor: "#7A0F6B")),
        p("High Voltage", PanelLook(connector: BoxStyle(fill: .ink, text: "#FFD100", pattern: .hazardBand, patternColor: "#FFD100"),
            header: BoxStyle(fill: "#FFD100", text: .ink, font: .impact), dividerColor: "#FFD100", borderColor: .ink)),
    ]

    static let clean: [LookPreset] = [
        p("Clean White", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white))),
        p("Blackout", PanelLook(connector: BoxStyle(fill: .ink, text: .white), header: BoxStyle(fill: .white, text: .ink),
                                dividerColor: "#8A8D8F", borderColor: .ink)),
        p("Steel Grey", PanelLook(connector: BoxStyle(fill: "#D5D9DC", text: .ink), header: BoxStyle(fill: "#3C444B", text: .white),
                                  dividerColor: "#3C444B")),
        p("Zebra", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white),
                             divider: .none, palette: ["#FFFFFF", "#CFD4D8"], paletteTarget: .connectors)),
        p("Ink Saver", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .white, text: .ink, pattern: .barBottom),
                                 divider: .ticks, borderMM: 0.25)),
        p("Drawing Office", PanelLook(connector: BoxStyle(fill: .white, text: "#0B3D91", font: .avenir), header: BoxStyle(fill: .white, text: "#0B3D91", font: .avenir, pattern: .frame, patternColor: "#0B3D91"),
                                      divider: .dashed, dividerColor: "#0B3D91", borderMM: 0.3)),
        p("Office Neutral", PanelLook(connector: BoxStyle(fill: "#F4F1EA", text: .ink, font: .helvetica, uppercase: false),
                                      header: BoxStyle(fill: "#5B6770", text: .white, font: .helvetica, uppercase: false), dividerColor: "#5B6770")),
        p("Soft Grey", PanelLook(connector: BoxStyle(fill: "#ECEEF0", text: "#2B2F33", font: .helvetica, uppercase: false),
            header: BoxStyle(fill: "#C3C9CE", text: "#2B2F33", font: .helvetica, uppercase: false), dividerMM: 0.2, dividerColor: "#8A8D8F", borderMM: 0.25)),
        p("Underlined", PanelLook(connector: BoxStyle(fill: .white, text: .ink, font: .helveticaCondensed),
            header: BoxStyle(fill: .white, text: .ink, font: .helveticaCondensed, pattern: .barBottom, patternColor: "#E4002B"), divider: .none, borderMM: 0.25)),
        p("Navy Office", PanelLook(connector: BoxStyle(fill: .white, text: "#14284B", font: .avenir),
            header: BoxStyle(fill: "#14284B", text: .white, font: .avenir), dividerColor: "#14284B")),
        p("Side Tab", PanelLook(connector: BoxStyle(fill: .white, text: .ink, align: .left, pattern: .barLeft, patternColor: "#3C444B"),
            header: BoxStyle(fill: "#3C444B", text: .white, align: .left), dividerColor: "#8A8D8F", borderColor: "#3C444B")),
        p("Titles Below", PanelLook(connector: BoxStyle(fill: .white, text: .ink),
            header: BoxStyle(fill: .ink, text: .white), headerAtBottom: true)),
    ]

    static let zones: [LookPreset] = [
        p("Colour Zones", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white),
                                    palette: zoneColors, paletteTarget: .groups, tint: .light)),
        p("Colour Zones Bold", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white),
                                         groupDividerMM: 0.9, palette: zoneColors, paletteTarget: .groups, tint: .full)),
        p("Zones on White", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white),
                                      palette: zoneColors, paletteTarget: .groups)),
        p("Zones on Black", PanelLook(connector: BoxStyle(fill: .ink, text: .white), header: BoxStyle(fill: .ink, text: .white),
                                      dividerColor: "#6B7278", borderColor: .ink, palette: zoneColors, paletteTarget: .groups)),
        p("A and B Feed", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white),
                                    palette: ["#D8001F", "#0057B8"], paletteTarget: .groups, tint: .light)),
        p("Hot and Cold Aisle", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white),
                                          palette: ["#FF6A13", "#00A9E0"], paletteTarget: .groups, tint: .full)),
        p("Fibre 12 Colour", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white),
                                       palette: fibre, paletteTarget: .connectors)),
        p("Pastel Zones", PanelLook(connector: BoxStyle(fill: .white, text: .ink),
            header: BoxStyle(fill: .ink, text: .white), dividerColor: "#6B7278", palette: ["#FFE38A", "#A9D2F5", "#FFC4A3", "#AEE3C0", "#F7B2BD", "#D6BDEB"], paletteTarget: .groups, tint: .light)),
        p("Earth Zones", PanelLook(connector: BoxStyle(fill: .white, text: .ink, font: .avenir),
            header: BoxStyle(fill: .ink, text: .white, font: .avenir), palette: ["#7A4A2B", "#4B5320", "#A63D1E", "#2F5D62", "#6B4C6E"], paletteTarget: .groups, tint: .light)),
        p("Ocean Zones", PanelLook(connector: BoxStyle(fill: .white, text: .ink),
            header: BoxStyle(fill: .ink, text: .white), dividerColor: "#0B2F4A", palette: ["#0B2F4A", "#00677F", "#0057B8", "#3B4CA8"], paletteTarget: .groups, tint: .light)),
        p("Red Green Blue", PanelLook(connector: BoxStyle(fill: .white, text: .ink),
            header: BoxStyle(fill: .ink, text: .white), groupDividerMM: 1, palette: ["#D8001F", "#007A3D", "#0057B8"], paletteTarget: .groups, tint: .full)),
        p("Rainbow Ports", PanelLook(connector: BoxStyle(fill: .white, text: .ink),
            header: BoxStyle(fill: .ink, text: .white), divider: .none, palette: ["#FF8A80", "#FFB866", "#FFE34D", "#9BE07F", "#7FD6E8", "#9DB8FF", "#D9A6F2"], paletteTarget: .connectors)),
    ]

    static let character: [LookPreset] = [
        p("Control Room", PanelLook(connector: BoxStyle(fill: "#0E1A14", text: "#4DFF88", font: .mono), header: BoxStyle(fill: "#4DFF88", text: "#0E1A14", font: .mono),
                                    divider: .ticks, dividerColor: "#4DFF88")),
        p("Amber Display", PanelLook(connector: BoxStyle(fill: "#1A1206", text: "#FFB000", font: .mono), header: BoxStyle(fill: "#FFB000", text: "#1A1206", font: .mono),
                                     divider: .dashed, dividerColor: "#FFB000")),
        p("Blueprint", PanelLook(connector: BoxStyle(fill: "#0A3A82", text: .white, font: .mono), header: BoxStyle(fill: "#0A3A82", text: .white, font: .mono, pattern: .frame, patternColor: "#BFD8FF"),
                                 divider: .dashed, dividerColor: "#BFD8FF")),
        p("Embossed Tape", PanelLook(connector: BoxStyle(fill: "#B3001B", text: .white, font: .rounded), header: BoxStyle(fill: "#7D0013", text: .white, font: .rounded),
                                     divider: .none, dividerColor: "#7D0013")),
        p("Field Olive", PanelLook(connector: BoxStyle(fill: "#4B5320", text: "#F2EFD9", font: .impact), header: BoxStyle(fill: "#F2EFD9", text: "#3A4118", font: .impact),
                                   dividerColor: "#F2EFD9", borderColor: "#3A4118")),
        p("Freight", PanelLook(connector: BoxStyle(fill: "#00796B", text: .white, font: .helveticaCondensed), header: BoxStyle(fill: "#FFD100", text: .ink, font: .helveticaCondensed),
                               dividerColor: .white, borderColor: .ink)),
        p("Studio Magenta", PanelLook(connector: BoxStyle(fill: "#E5007D", text: .white, font: .futura), header: BoxStyle(fill: .ink, text: "#FF7AC0", font: .futura),
                                      dividerColor: .ink)),
        p("Cyan Line", PanelLook(connector: BoxStyle(fill: "#00B5E2", text: .ink, font: .helveticaCondensed, pattern: .barBottom, patternColor: .ink), header: BoxStyle(fill: .ink, text: "#5DDCFF", font: .helveticaCondensed))),
        p("Night Vision", PanelLook(connector: BoxStyle(fill: "#1B0505", text: "#FF6B5E", font: .mono),
            header: BoxStyle(fill: "#FF6B5E", text: "#1B0505", font: .mono), divider: .ticks, dividerColor: "#FF6B5E")),
        p("Synthwave", PanelLook(connector: BoxStyle(fill: "#241046", text: "#FF7AD9", font: .futura),
            header: BoxStyle(fill: "#FF7AD9", text: "#241046", font: .futura), dividerColor: "#38E1FF")),
        p("Kraft Paper", PanelLook(connector: BoxStyle(fill: "#D2A874", text: "#3B2412", font: .rounded, uppercase: false),
            header: BoxStyle(fill: "#3B2412", text: "#F3DFC1", font: .rounded, uppercase: false), divider: .dashed, dividerColor: "#3B2412")),
        p("Brass Plate", PanelLook(connector: BoxStyle(fill: "#C9A24A", text: "#231A05", font: .futura, pattern: .frame, patternColor: "#231A05"),
            header: BoxStyle(fill: "#231A05", text: "#E8C872", font: .futura), divider: .none, borderColor: "#231A05")),
        p("Racing Green", PanelLook(connector: BoxStyle(fill: "#0B3D2E", text: "#F5E9C8", font: .futura),
            header: BoxStyle(fill: "#F5E9C8", text: "#0B3D2E", font: .futura), dividerColor: "#F5E9C8", borderColor: "#0B3D2E")),
        p("Black Tape", PanelLook(connector: BoxStyle(fill: .ink, text: .white, font: .rounded),
            header: BoxStyle(fill: .ink, text: .white, font: .rounded, pattern: .barBottom, patternColor: .white), divider: .none, borderColor: .ink)),
    ]

    static let stage: [LookPreset] = [
        p("Stage Black", PanelLook(connector: BoxStyle(fill: .ink, text: .white), header: BoxStyle(fill: "#FFD100", text: .ink),
                                   dividerColor: "#6B7278", groupDividerMM: 1, borderColor: .ink)),
        p("Gaffer Grey", PanelLook(connector: BoxStyle(fill: "#3A3D40", text: .white, font: .helveticaCondensed),
                                   header: BoxStyle(fill: .white, text: "#3A3D40", font: .helveticaCondensed),
                                   dividerColor: "#8A8D8F", borderColor: "#3A3D40")),
        p("Scribble Strip", PanelLook(connector: BoxStyle(fill: .white, text: .ink, font: .narrow, uppercase: false),
                                      header: BoxStyle(fill: "#2B2F33", text: .white, font: .narrow), divider: .dashed, borderMM: 0.3)),
        p("Console Blue", PanelLook(connector: BoxStyle(fill: "#1F4E9E", text: .white), header: BoxStyle(fill: "#FFB000", text: .ink),
                                    dividerColor: .white, groupDividerMM: 1, borderColor: "#1F4E9E")),
        p("Broadcast Red", PanelLook(connector: BoxStyle(fill: "#C8102E", text: .white, font: .helveticaCondensed),
                                     header: BoxStyle(fill: .ink, text: .white, font: .helveticaCondensed),
                                     dividerColor: .white, borderColor: .ink)),
        p("Road Case", PanelLook(connector: BoxStyle(fill: "#2E2E2E", text: "#FFD100", font: .impact),
                                 header: BoxStyle(fill: "#FFD100", text: .ink, font: .impact, pattern: .hazardEnds, patternColor: .ink),
                                 headerShare: 0.4, dividerColor: "#FFD100", groupDividerMM: 1, borderMM: 0.6, borderColor: .ink)),
        p("Signal Flow", PanelLook(connector: BoxStyle(fill: .white, text: .ink), header: BoxStyle(fill: .ink, text: .white),
                                   groupDividerMM: 1, palette: ["#00A651", "#E4002B", "#0057B8", "#FFD100", "#7A3DB8", "#FF6A13"],
                                   paletteTarget: .groups, tint: .full)),
        p("Hazard Header", PanelLook(connector: BoxStyle(fill: .white, text: .ink),
                                     header: BoxStyle(fill: "#FFD100", text: .ink, pattern: .hazardEnds, patternColor: .ink),
                                     headerShare: 0.4, groupDividerMM: 1, borderMM: 0.6)),
        p("Split Colour", PanelLook(connector: BoxStyle(fill: "#F4F6F7", text: .ink, pattern: .barTop, patternColor: "#0057B8"),
                                    header: BoxStyle(fill: "#0057B8", text: .white), groupDividerMM: 0.8)),
        p("Front of House", PanelLook(connector: BoxStyle(fill: "#F4F6F7", text: .ink, font: .helveticaCondensed),
            header: BoxStyle(fill: "#7A0019", text: .white, font: .helveticaCondensed), dividerColor: "#7A0019", groupDividerMM: 1)),
        p("Monitor World", PanelLook(connector: BoxStyle(fill: .ink, text: "#5DDCFF", font: .helveticaCondensed),
            header: BoxStyle(fill: "#5DDCFF", text: .ink, font: .helveticaCondensed), dividerColor: "#5DDCFF", borderColor: .ink)),
        p("Lighting Purple", PanelLook(connector: BoxStyle(fill: "#4B1F7A", text: .white),
            header: BoxStyle(fill: "#FFD100", text: .ink), dividerColor: .white, groupDividerMM: 1, borderColor: "#4B1F7A")),
        p("Festival", PanelLook(connector: BoxStyle(fill: "#FF5C8A", text: .ink, font: .impact),
            header: BoxStyle(fill: "#FFE100", text: .ink, font: .impact), groupDividerMM: 1)),
        p("Outside Broadcast", PanelLook(connector: BoxStyle(fill: "#0B1F3A", text: .white, font: .helveticaCondensed),
            header: BoxStyle(fill: "#FF6A13", text: .ink, font: .helveticaCondensed), dividerColor: "#8FA3BF", groupDividerMM: 1, borderColor: "#0B1F3A")),
    ]

    public static let looks: [LookSection] = [
        LookSection(title: "Safety", looks: safety),
        LookSection(title: "Stage & broadcast", looks: stage),
        LookSection(title: "Colour coded", looks: zones),
        LookSection(title: "Clean", looks: clean),
        LookSection(title: "Character", looks: character),
    ]

    private static func e(_ name: String, _ s: StyleOverride) -> ElementPreset {
        ElementPreset(id: "builtin.e." + name.lowercased().replacingOccurrences(of: " ", with: "-"), name: name, style: s)
    }

    /// One-click styles for single connectors and group headers.
    public static let elements: [ElementPreset] = [
        e("Uplink", .init(fill: "#0057B8", text: .white, pattern: LabelPattern.none)),
        e("Critical", .init(fill: "#D8001F", text: .white, pattern: LabelPattern.none)),
        e("Do not unplug", .init(fill: "#FFD100", text: .ink, pattern: .hazardBand, patternColor: .ink)),
        e("Spare", .init(fill: "#E3E6E8", text: "#4A5157", pattern: .hatch, patternColor: .ink)),
        e("PoE", .init(fill: "#FF6A13", text: .ink, pattern: LabelPattern.none)),
        e("Wi-Fi", .init(fill: "#00A9E0", text: .ink, pattern: LabelPattern.none)),
        e("Voice", .init(fill: "#7A3DB8", text: .white, pattern: LabelPattern.none)),
        e("Server", .init(fill: "#007A3D", text: .white, pattern: LabelPattern.none)),
        e("Camera", .init(fill: .ink, text: "#FFD100", pattern: LabelPattern.none)),
        e("Fault", .init(fill: .white, text: "#D8001F", pattern: .frame, patternColor: "#D8001F")),
        e("Fibre", .init(fill: "#5FD9E0", text: .ink, pattern: .barLeft, patternColor: "#007C89")),
        e("Mic", .init(fill: "#E4002B", text: .white, pattern: LabelPattern.none)),
        e("Line", .init(fill: "#0057B8", text: .white, pattern: LabelPattern.none)),
        e("Send", .init(fill: "#FF6A13", text: .ink, pattern: .barLeft, patternColor: .ink)),
        e("Return", .init(fill: "#00A651", text: .ink, pattern: .barLeft, patternColor: .ink)),
        e("DMX", .init(fill: "#7A3DB8", text: .white, pattern: LabelPattern.none)),
        e("Video", .init(fill: "#FFD100", text: .ink, pattern: .barBottom, patternColor: .ink)),
        e("Talkback", .init(fill: "#00A9E0", text: .ink, pattern: LabelPattern.none)),
        e("Phantom +48V", .init(fill: "#FFD100", text: .ink, pattern: .hazardBand, patternColor: .ink)),
        e("Mains", .init(fill: .ink, text: "#FF6A13", pattern: .frame, patternColor: "#FF6A13")),
        e("Reserved", .init(fill: .white, text: .ink, pattern: .barTop, patternColor: "#FF6A13")),
        e("Backup", .init(fill: "#3C444B", text: .white, pattern: .barLeft, patternColor: "#FFD100")),
        e("Guest", .init(fill: "#FF9EB5", text: .ink, pattern: LabelPattern.none)),
        e("Door", .init(fill: "#8B5A2B", text: .white, pattern: LabelPattern.none)),
        e("Audio network", .init(fill: "#CCFF00", text: .ink, pattern: .barBottom, patternColor: .ink)),
        e("Intercom", .init(fill: .white, text: "#0057B8", pattern: .frame, patternColor: "#0057B8")),
        e("Test", .init(fill: .white, text: .ink, pattern: .hazardBand, patternColor: "#7A3DB8")),
    ]

    /// Bright, high-contrast label stock colours.
    public static let swatches: [RGB] = [
        "#FFD100", "#FF9E1B", "#FF6A13", "#E4002B", "#E5007D", "#7A3DB8", "#0057B8", "#00A9E0",
        "#5FD9E0", "#00A651", "#007A3D", "#CCFF00", "#8B5A2B", "#FFFFFF", "#CFD4D8", "#8A8D8F",
        "#3C444B", "#111111",
    ]

    public struct Template: Identifiable {
        public var name: String, detail: String
        public var width: Double, height: Double
        public var count: Int
        public var id: String { name }
        public func panel(look: PanelLook) -> PatchPanel {
            PatchPanel(name: name, widthMM: width, heightMM: height, count: count, look: look)
        }
    }

    /// Starting sizes. Hardware varies, so people measure and adjust.
    public static let templates: [Template] = [
        .init(name: "1U 12× Neutrik D", detail: "402 × 12 mm, 33.5 mm per slot", width: 402, height: 12, count: 12),
        .init(name: "1U 8× Neutrik D", detail: "268 × 12 mm, 33.5 mm per slot", width: 268, height: 12, count: 8),
        .init(name: "24-port panel", detail: "432 × 10 mm", width: 432, height: 10, count: 24),
        .init(name: "12-port strip", detail: "216 × 10 mm", width: 216, height: 10, count: 12),
        .init(name: "8-port strip", detail: "144 × 10 mm", width: 144, height: 10, count: 8),
        .init(name: "6-port insert", detail: "96 × 9 mm", width: 96, height: 9, count: 6),
        .init(name: "4-port insert", detail: "64 × 9 mm", width: 64, height: 9, count: 4),
        .init(name: "Fibre 12 duplex", detail: "240 × 12 mm", width: 240, height: 12, count: 12),
        .init(name: "Tall 24-port panel", detail: "432 × 16 mm", width: 432, height: 16, count: 24),
    ]

    public static func newProject() -> Project {
        Project(panels: [templates[0].panel(look: defaultLook)])
    }

    public static func exampleProject() -> Project {
        var a = PatchPanel(name: "Rack A1 – Office floor", widthMM: 432, heightMM: 12, count: 24, look: zones[0].look, numbers: .top, padNumbers: true)
        a.setNames(["Desk 01", "Desk 02", "Desk 03", "Desk 04", "Desk 05", "Desk 06", "Meet A", "Meet B", "Meet C", "Lobby", "Kitchen", "Spare",
                    "AP North", "AP South", "AP East", "AP West", "Print 1", "Print 2", "Cam 1", "Cam 2", "Cam 3", "Cam 4", "Door", "Alarm"], from: 0)
        a.addGroup(0..<6, title: "Desks")
        a.addGroup(6..<12, title: "Rooms")
        a.addGroup(12..<16, title: "Wi-Fi")
        a.addGroup(16..<18, title: "Printers")
        a.addGroup(18..<24, title: "Security")
        a.connectors[11].style = elements[3].style
        var b = PatchPanel(name: "Rack A1 – Servers", widthMM: 216, heightMM: 12, count: 12, look: safety[1].look)
        b.setNames(NamePattern.expand("SRV-{01}", count: 8) + ["SAN A", "SAN B", "Core 1", "Core 2"], from: 0)
        b.addGroup(0..<8, title: "Production – do not unplug")
        b.addGroup(8..<10, title: "Storage")
        b.addGroup(10..<12, title: "Uplink")
        b.connectors[10].style = elements[0].style
        b.connectors[11].style = elements[0].style
        var c = PatchPanel(name: "Fibre tray", widthMM: 168, heightMM: 12, count: 12, look: zones[6].look, numbers: .top, padNumbers: true)
        c.setNames(["Bldg A", "Bldg A", "Bldg B", "Bldg B", "Bldg C", "Bldg C", "ISP 1", "ISP 2", "Spare", "Spare", "Spare", "Spare"], from: 0)
        c.addGroup(0..<12, title: "OS2 single mode – to MDF")
        var d = PatchPanel(name: "Lab insert", widthMM: 96, heightMM: 9, count: 6, look: character[0].look)
        d.setNames(["PLC 1", "PLC 2", "HMI", "Drive", "I/O", "Test"], from: 0)
        d.copies = 2
        return Project(panels: [a, b, c, d])
    }
}
