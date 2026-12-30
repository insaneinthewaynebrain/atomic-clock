import SwiftUI
import WatchCore

struct WatchesView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @State private var showing = WatchStatus.owned

    var body: some View {
        let list = store.saved.watches.filter { $0.status == showing }
        Page {
            Text("Your watches").font(.largeTitle.weight(.medium))
            Picker("Show", selection: $showing) {
                Text("Mine").tag(WatchStatus.owned); Text("Wish list").tag(WatchStatus.wishlist); Text("Sold").tag(WatchStatus.sold)
            }
            .pickerStyle(.segmented)
            if list.isEmpty {
                Text(showing == .owned ? "Tap + to add a watch." : showing == .wishlist ? "Nothing on your wish list yet." : "Watches you sell will be kept here.")
                    .opacity(0.8).padding(.vertical, 40).frame(maxWidth: .infinity)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(list) { w in NavigationLink(value: w.id) { tile(w) }.foregroundStyle(.white) }
            }
        }
        .navigationDestination(for: String.self) { WatchView(id: $0) }
    }

    private func tile(_ w: Watch) -> some View {
        let on = store.wearing?.id == w.id, days = store.daysThisYear(w.id)
        return VStack(alignment: .leading, spacing: 3) {
            WatchPicture(watch: w, height: 138).frame(maxWidth: .infinity).padding(.bottom, 8)
            Text(w.name).font(.headline).lineLimit(1)
            Text(on ? "On your wrist" : showing != .owned ? (w.brand ?? " ") : days == 1 ? "Worn 1 day this year" : "Worn \(days) days this year")
                .font(.footnote).foregroundStyle(on ? look.accent : .white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .card(14)
        .overlay { if on { RoundedRectangle(cornerRadius: 28).strokeBorder(look.accent, lineWidth: 2) } }
        .accessibilityElement(children: .combine)
    }
}
