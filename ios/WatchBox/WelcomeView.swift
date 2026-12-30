import SwiftUI
import UniformTypeIdentifiers
import WatchCore

struct WelcomeView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var importing = false

    private static let wall: [(dial: String, strap: String, back: UInt32)] = [
        ("silver", "", 0xE4E5E8), ("orange", "", 0x3A2015), ("blue", "steel", 0xCFDCF5), ("black", "", 0xD9D9DB),
        ("red", "", 0x4A1520), ("green", "brown", 0xD8E6DC), ("yellow", "", 0x33301C), ("sky", "steel", 0xDFEEF4),
        ("grey", "", 0xC9CBCE), ("pink", "steel", 0x3C2427), ("purple", "", 0xDED4EF), ("white", "brown", 0x26282B),
        ("black", "steel", 0x5A2A0A), ("navy", "", 0xE4E5E8), ("champagne", "brown", 0x2B2118), ("teal", "", 0xDDE9E8),
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            Backdrop()
            GeometryReader { geo in
                let w = geo.size.width * 1.24
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 10), count: 4), spacing: 10) {
                    ForEach(Self.wall.indices, id: \.self) { i in
                        let t = Self.wall[i]
                        DrawnWatch(watch: { var x = Watch(id: "\(i)", name: ""); (x.dial, x.strap) = (t.dial, t.strap); return x }())
                            .padding(.vertical, 8).frame(maxWidth: .infinity).frame(height: w * 0.3)
                            .background(Color(hex: t.back), in: .rect(cornerRadius: 24)).clipShape(.rect(cornerRadius: 24))
                    }
                }
                .frame(width: w).rotationEffect(.degrees(-7)).offset(x: -geo.size.width * 0.12, y: -10)
            }
            .ignoresSafeArea().accessibilityHidden(true)
            LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: .black.opacity(0.95), location: 0.62), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                (Text("Every watch you own. ") + Text("And the story behind it.").foregroundStyle(.white.opacity(0.68)))
                    .font(.largeTitle.weight(.medium)).padding(.bottom, 10)
                Button("Add your first watch") { adding = true }.buttonStyle(BigButton())
                Button("Bring my watches from the web app") { importing = true }.buttonStyle(BigButton(quiet: true))
                Button("Look round with sample watches") { store.addSamples() }.frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(.white)
            }
            .frame(maxWidth: 560).padding(20)
        }
        .foregroundStyle(.white)
        .sheet(isPresented: $adding) { EditWatchView(watch: nil) }
        .backupImporter(isPresented: $importing)
    }
}

extension View { func backupImporter(isPresented: Binding<Bool>) -> some View { modifier(BackupImporter(choosing: isPresented)) } }

private struct BackupImporter: ViewModifier {
    @Environment(Store.self) private var store
    @Binding var choosing: Bool
    @State private var working = false
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.json]) { picked in
                guard case .success(let url) = picked else { return }
                working = true
                Task {
                    defer { working = false }
                    do {
                        let r = try await store.importBackup(url)
                        message = "\(r.watches) watches came across." + (r.missing > 0 ? " \(r.missing) photos or documents weren’t in the file, so they’re missing here." : "")
                    } catch is WebBackup.Problem {
                        message = "That isn’t a file from the web app’s “Export everything” button. Nothing was changed."
                    } catch {
                        message = "The file couldn’t be brought in. Your iPhone may be full. Your watches here haven’t been changed."
                    }
                }
            }
            .overlay { if working { ProgressView("Bringing your watches across").padding(24).background(.regularMaterial, in: .rect(cornerRadius: 24)) } }
            .alert("Your watches", isPresented: .init(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
    }
}
