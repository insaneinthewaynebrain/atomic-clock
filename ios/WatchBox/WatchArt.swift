import SwiftUI
import WatchCore

/// The colours used to draw a watch that has no photo yet, and to colour its days in the calendar.
struct DialColour: Sendable {
    var light: Color, dark: Color
    /// Readable on `light`.
    var ink: Color

    static let known: [(words: [String], light: UInt32, dark: UInt32, darkInk: Bool)] = [
        (["sky", "ice", "turquoise", "tiffany", "teal", "aqua"], 0x8FD6EE, 0x4F9FC4, true),
        (["navy"], 0x3E62B8, 0x0E2350, false), (["blue"], 0x2F7BFF, 0x0A2F7A, false),
        (["orange"], 0xFF8A1F, 0xC93A00, true), (["green", "khaki", "olive"], 0x1FC47A, 0x04603A, true),
        (["red", "burgundy", "maroon"], 0xE8355A, 0x8A0F2B, false), (["pink", "salmon", "rose", "coral"], 0xFFC4C8, 0xC77F86, true),
        (["yellow", "gold", "champagne"], 0xFFD52E, 0xD49A00, true), (["purple", "violet"], 0x8F52F5, 0x4A1A9E, false),
        (["brown", "bronze", "tobacco", "chocolate"], 0x9A6240, 0x4B2812, false),
        (["white", "silver", "cream", "ivory", "panda"], 0xF0F2F4, 0xA6ADB4, true), (["grey", "gray", "slate"], 0x8B9198, 0x4A4F55, true),
    ]
    static func of(_ watch: Watch) -> DialColour {
        let text = (watch.dial ?? "").lowercased()
        // "Black with orange hands" is a black dial: the colour named first wins.
        let hit = known.compactMap { k in k.words.compactMap { text.range(of: $0)?.lowerBound }.min().map { (at: $0, k: k) } }.min { $0.at < $1.at }
        if let black = text.range(of: "black")?.lowerBound, black < (hit?.at ?? text.endIndex) { return plain }
        guard let k = hit?.k else { return plain }
        return DialColour(light: Color(hex: k.light), dark: Color(hex: k.dark), ink: k.darkInk ? .black : .white)
    }
    static let plain = DialColour(light: Color(hex: 0x4A4E55), dark: Color(hex: 0x0B0C0D), ink: .white)
}

/// A drawn stand-in for a watch without a photo.
struct DrawnWatch: View {
    var watch: Watch
    var body: some View {
        Canvas { g, size in
            let s = min(size.width / 100, size.height / 128)
            g.translateBy(x: size.width / 2, y: size.height / 2); g.scaleBy(x: s, y: s)
            let d = DialColour.of(watch)
            func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)) }
            let steel = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Color(hex: 0xF2F4F5), Color(hex: 0x8F979D), Color(hex: 0xD5DADD)]), startPoint: .init(x: -45, y: -45), endPoint: .init(x: 45, y: 45))
            let strapText = (watch.strap ?? "").lowercased()
            let strap: GraphicsContext.Shading = strapText.contains("brown") || strapText.contains("tan") ? .color(Color(hex: 0x7A4526))
                : ["steel", "bracelet", "metal", "titanium", "jubilee", "oyster"].contains(where: strapText.contains) ? steel : .color(Color(hex: 0x232326))
            for flip in [1.0, -1.0] {
                g.fill(Path { p in p.move(to: .init(x: -20, y: -64 * flip)); p.addLine(to: .init(x: 20, y: -64 * flip)); p.addLine(to: .init(x: 25, y: -38 * flip)); p.addLine(to: .init(x: -25, y: -38 * flip)) }, with: strap)
            }
            g.fill(Path(roundedRect: CGRect(x: 43, y: -5, width: 6, height: 10), cornerRadius: 1.6), with: steel)
            g.fill(circle(45), with: steel)
            g.fill(circle(42), with: .color(Color(hex: 0x151517)))
            for i in 0..<60 {
                var t = g; t.rotate(by: .degrees(Double(i) * 6))
                t.stroke(Path { $0.move(to: .init(x: 0, y: -40.5)); $0.addLine(to: .init(x: 0, y: i % 5 == 0 ? -37 : -38.9)) }, with: .color(.white), lineWidth: i % 5 == 0 ? 0.9 : 0.4)
            }
            g.fill(circle(33.5), with: .radialGradient(Gradient(colors: [d.light, d.dark]), center: .init(x: -9, y: -13), startRadius: 0, endRadius: 58))
            g.stroke(circle(33.5), with: .color(Color(hex: 0xE3E7E9)), lineWidth: 1)
            let lume = Color(hex: 0xF6F6EE), edge = Color.black.opacity(0.35)
            for i in 0..<12 {
                var t = g; t.rotate(by: .degrees(Double(i) * 30))
                let mark = i % 3 == 0 ? Path(roundedRect: CGRect(x: -1.6, y: -29.5, width: 3.2, height: 8), cornerRadius: 0.8) : Path(ellipseIn: CGRect(x: -1.9, y: -27.9, width: 3.8, height: 3.8))
                t.stroke(mark, with: .color(edge), lineWidth: 0.6); t.fill(mark, with: .color(lume))
            }
            func hand(_ angle: Double, _ length: CGFloat, _ width: CGFloat, _ colour: Color) {
                var t = g; t.rotate(by: .degrees(angle))
                let p = Path { $0.move(to: .init(x: 0, y: length * 0.18)); $0.addLine(to: .init(x: 0, y: -length)) }
                t.stroke(p, with: .color(edge), style: .init(lineWidth: width + 0.7, lineCap: .round)); t.stroke(p, with: .color(colour), style: .init(lineWidth: width, lineCap: .round))
            }
            hand(305, 16, 3.4, lume); hand(52, 25, 2.5, lume); hand(200, 28, 0.8, Color(hex: 0xFF6A1F))
            g.fill(circle(2.2), with: .color(.white))
        }
        .aspectRatio(100 / 128, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The owner's own photo if there is one, otherwise a drawing.
struct WatchPicture: View {
    @Environment(Store.self) private var store
    @Environment(\.displayScale) private var scale
    var watch: Watch
    var height: CGFloat
    @State private var image: UIImage?

    private var pictureID: String? { watch.faceID ?? watch.photoIDs.first }
    private var cutOut: Bool { watch.faceID != nil && watch.faceShape == "cutout" }
    private var corner: CGFloat {
        guard watch.faceID != nil else { return height * 0.14 }
        return ["square", "rect"].contains(watch.faceShape) ? height * 0.14 : height / 2
    }

    var body: some View {
        Group {
            if let image {
                if cutOut { Image(uiImage: image).resizable().scaledToFit().frame(height: height) }
                else { Image(uiImage: image).resizable().scaledToFill().frame(width: height, height: height).clipShape(.rect(cornerRadius: corner)) }
            } else { DrawnWatch(watch: watch).frame(height: height) }
        }
        .shadow(color: .black.opacity(0.5), radius: height * 0.05, y: height * 0.04)
        .accessibilityHidden(true)
        .task(id: pictureID) { image = if let pictureID { await store.picture(pictureID, side: height * scale) } else { nil } }
    }
}
