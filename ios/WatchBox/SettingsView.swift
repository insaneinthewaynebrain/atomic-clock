import SwiftUI
import WatchCore

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("look") private var lookID = Look.ember.id
    @State private var importing = false

    var body: some View {
        NavigationStack {
            Page(clearance: 24) {
                Text("Choose your look").font(.title2.weight(.medium))
                HStack(spacing: 12) { ForEach(Look.all) { choice($0) } }
                Text("Your watches").font(.title2.weight(.medium)).padding(.top, 12)
                Button("Bring my watches from the web app") { importing = true }.buttonStyle(BigButton(quiet: true))
                Text("In the web app, use “Export everything”, save the file, then choose it here.").font(.footnote).opacity(0.8)
                if store.hasSamples { Button("Remove the sample watches") { dismiss(); store.removeSamples() }.buttonStyle(BigButton(quiet: true)) }
                if store.damagedCopy != nil { Text("Your saved watches couldn’t be read last time. The old file has been kept safe on this iPhone.").font(.footnote).card() }
                Text("Your collection stays on this iPhone. The app only goes online to ask Apple’s time server for the exact time.").font(.footnote).opacity(0.8).padding(.top, 8)
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .environment(\.look, Look.named(lookID)).tint(Look.named(lookID).accent)
        .backupImporter(isPresented: $importing)
    }

    private func choice(_ l: Look) -> some View {
        let on = l.id == lookID
        return Button { withAnimation(.easeInOut(duration: 0.35)) { lookID = l.id } } label: {
            VStack(alignment: .leading, spacing: 4) {
                ZStack {
                    Backdrop(glowing: true).ignoresSafeArea(edges: [])
                    VStack(spacing: 12) {
                        DrawnWatch(watch: { var w = Watch(id: "x", name: ""); (w.dial, w.strap) = l == .steel ? ("silver", "steel") : ("black", "rubber"); return w }()).frame(height: 104)
                        Capsule().fill(l.fill).frame(width: 92, height: 22)
                    }
                }
                .environment(\.look, l).frame(height: 176).clipShape(.rect(cornerRadius: 22)).padding(.bottom, 6)
                HStack { Text(l.name).font(.headline); Spacer(); Image(systemName: on ? "checkmark.circle.fill" : "circle") }
                Text(l.about).font(.footnote).opacity(0.8).multilineTextAlignment(.leading)
            }
            .padding(10).background(.white.opacity(0.07), in: .rect(cornerRadius: 30))
            .overlay { RoundedRectangle(cornerRadius: 30).strokeBorder(on ? l.accent : .white.opacity(0.15), lineWidth: on ? 2.5 : 1) }
        }
        .foregroundStyle(.white).accessibilityLabel(l.name).accessibilityHint(l.about).accessibilityAddTraits(on ? .isSelected : [])
    }
}
