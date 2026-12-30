import SwiftUI
import UniformTypeIdentifiers
import WatchCore

struct WelcomeView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var importing = false

    private static let wall = ["silver", "blue", "black", "orange", "green", "white", "red", "sky", "champagne", "black", "purple", "silver",
                               "teal", "grey", "yellow", "navy", "pink", "black", "bronze", "blue"]

    var body: some View {
        ZStack(alignment: .bottom) {
            Backdrop()
            GeometryReader { geo in
                let d = geo.size.width / 2.9
                VStack(spacing: 14) {
                    ForEach(0..<5, id: \.self) { row in
                        HStack(spacing: 14) {
                            ForEach(0..<4, id: \.self) { i in
                                DrawnWatch(watch: { var x = Watch(id: "", name: ""); x.dial = Self.wall[row * 4 + i]; return x }()).frame(width: d, height: d)
                            }
                        }
                        .offset(x: row % 2 == 0 ? 0 : -d * 0.5)
                    }
                }
                .frame(width: geo.size.width).offset(x: d * 0.25, y: -d * 0.2)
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
