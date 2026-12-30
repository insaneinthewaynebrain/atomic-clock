import SwiftUI

/// Everything that differs between one look and another. Screens ask the look; they never name a colour themselves.
struct Look: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var about: String
    var accent: Color
    /// Text and icons on top of the accent.
    var onAccent: Color
    var fill: LinearGradient
    var card: Color
    var cardEdge: Color
    var bar: Color
    /// The glowing panel behind a watch's papers.
    var glow: [Color]
    /// Filled circles when true, one glass strip when false.
    var roundTabs: Bool

    static let ember = Look(
        id: "ember", name: "Ember", about: "Black with glowing orange",
        accent: Color(hex: 0xFF7A1F), onAccent: Color(hex: 0x1A0A00),
        fill: LinearGradient(colors: [Color(hex: 0xFF8A2E), Color(hex: 0xFF6A0A)], startPoint: .top, endPoint: .bottom),
        card: Color(hex: 0x1B1B1D), cardEdge: .clear, bar: Color(hex: 0x444448),
        glow: [Color(hex: 0xF56400), Color(hex: 0x8F3600), Color(hex: 0x1D0B00)], roundTabs: true)
    static let steel = Look(
        id: "steel", name: "Black steel", about: "Smoky black with polished silver",
        accent: Color(hex: 0xE9EAEC), onAccent: Color(hex: 0x111214),
        fill: LinearGradient(colors: [Color(hex: 0xFAFAFA), Color(hex: 0xBFC2C7)], startPoint: .top, endPoint: .bottom),
        card: .white.opacity(0.09), cardEdge: .white.opacity(0.2), bar: Color(hex: 0x6B6E75),
        glow: [Color(hex: 0x4A5D63), Color(hex: 0x2B343A), Color(hex: 0x1A1519)], roundTabs: false)
    static let all = [ember, steel]
    static func named(_ id: String) -> Look { all.first { $0.id == id } ?? ember }
    static func == (a: Look, b: Look) -> Bool { a.id == b.id }
}

extension EnvironmentValues { @Entry var look = Look.ember }

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// The page behind everything.
struct Backdrop: View {
    @Environment(\.look) private var look
    var glowing = false
    var body: some View {
        ZStack {
            Color(hex: look == .steel ? 0x0F1011 : 0x000000)
            if look == .steel {
                RadialGradient(colors: [Color(hex: 0x33474C), .clear], center: .init(x: 0.75, y: 0.25), startRadius: 0, endRadius: 420)
                RadialGradient(colors: [Color(hex: 0x3A2430), .clear], center: .init(x: 0.35, y: 1), startRadius: 0, endRadius: 380)
            } else if glowing {
                RadialGradient(colors: [Color(hex: 0x8A3600), Color(hex: 0x1D0B00), .black], center: .init(x: 0.5, y: 0.4), startRadius: 0, endRadius: 420)
            }
        }
        .ignoresSafeArea()
    }
}

/// A scrolling page: backdrop, and content kept to a readable width on big or unfolded screens.
struct Page<Content: View>: View {
    var glowing = false
    /// Room for the floating buttons, so the last thing on the page can always be scrolled clear of them.
    var clearance: CGFloat = 96
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .frame(maxWidth: 640).padding(.horizontal, 18).padding(.bottom, clearance).frame(maxWidth: .infinity)
        }
        .background(Backdrop(glowing: glowing))
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

struct Card: ViewModifier {
    @Environment(\.look) private var look
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(look.card, in: .rect(cornerRadius: 28))
            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(look.cardEdge) }
    }
}
extension View { func card(_ padding: CGFloat = 16) -> some View { modifier(Card(padding: padding)) } }

struct BigButton: ButtonStyle {
    @Environment(\.look) private var look
    var quiet = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 54).padding(.horizontal, 12)
            .foregroundStyle(quiet ? Color.white : look.onAccent)
            .background(quiet ? AnyShapeStyle(.white.opacity(0.14)) : AnyShapeStyle(look.fill), in: .rect(cornerRadius: 27))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct TabBar: View {
    @Environment(\.look) private var look
    @Binding var tab: Tab
    @Binding var adding: Bool

    var body: some View {
        HStack(spacing: look.roundTabs ? 10 : 2) {
            button(.today); button(.watches)
            Button { adding = true } label: { face("plus", on: false) }.accessibilityLabel("Add a watch")
            button(.time); button(.calendar)
        }
        .padding(look.roundTabs ? 0 : 5)
        .background {
            if !look.roundTabs { Capsule().fill(.ultraThinMaterial).overlay { Capsule().strokeBorder(.white.opacity(0.25)) } }
        }
        .padding(.vertical, 8).frame(maxWidth: .infinity)
        .background { LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false) }
    }
    private func button(_ t: Tab) -> some View {
        Button { tab = t } label: { face(t.icon, on: tab == t) }
            .accessibilityLabel(t.title).accessibilityAddTraits(tab == t ? .isSelected : [])
    }
    private func face(_ icon: String, on: Bool) -> some View {
        Image(systemName: icon).font(.system(size: 20, weight: .medium)).frame(width: 54, height: 54)
            .foregroundStyle(on ? Color.black : .white)
            .background(on ? AnyShapeStyle(look == .steel ? AnyShapeStyle(look.fill) : AnyShapeStyle(.white)) : AnyShapeStyle(look.roundTabs ? Color(hex: 0x353538) : .clear), in: .circle)
            .contentShape(.circle)
    }
}
