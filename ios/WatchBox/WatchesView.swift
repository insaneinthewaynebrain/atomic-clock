import SwiftUI
import WatchCore

struct WatchesView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @State private var showing = WatchStatus.owned
    @State private var adding = false

    var body: some View {
        let list = store.saved.watches.filter { $0.status == showing }
        Page {
            Picker("Show", selection: $showing) {
                Text("Mine").tag(WatchStatus.owned); Text("Wish list").tag(WatchStatus.wishlist); Text("Sold").tag(WatchStatus.sold)
            }
            .pickerStyle(.segmented)
            if list.isEmpty {
                VStack(spacing: 14) {
                    Text(showing == .owned ? "No watches here yet." : showing == .wishlist ? "Nothing on your wish list yet." : "Watches you sell will be kept here.").opacity(0.8)
                    if showing != .sold { Button("Add a watch") { adding = true }.buttonStyle(BigButton(quiet: true)) }
                }
                .padding(.vertical, 40).frame(maxWidth: .infinity)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(list) { w in NavigationLink(value: w.id) { tile(w) }.foregroundStyle(.white) }
            }
        }
        .navigationTitle("Your watches")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Add a watch") { adding = true } } }
        .sheet(isPresented: $adding) { EditWatchView(watch: nil) }
        .navigationDestination(for: String.self) { WatchView(id: $0) }
    }

    private func tile(_ w: Watch) -> some View {
        let on = store.wearing?.id == w.id, days = store.daysThisYear(w.id)
        return VStack(spacing: 3) {
            WatchPicture(watch: w, size: 126).padding(.bottom, 10)
            Text(w.name).font(.headline).lineLimit(1)
            Text(on ? "On your wrist" : showing != .owned ? (w.brand ?? " ") : days == 0 ? "Not worn this year" : days == 1 ? "Worn 1 day" : "Worn \(days) days")
                .font(.footnote.weight(on ? .semibold : .regular)).foregroundStyle(on ? look.accent : .white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).card(14)
        .overlay { if on { RoundedRectangle(cornerRadius: 28).strokeBorder(look.accent, lineWidth: 2) } }
        .accessibilityElement(children: .combine)
    }
}
