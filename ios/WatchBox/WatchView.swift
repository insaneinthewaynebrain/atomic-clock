import SwiftUI
import WatchCore

struct WatchView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var id: String
    @State private var editing = false
    @State private var deleting = false

    var body: some View {
        if let w = store.watch(id) { page(w) } else { Backdrop() }
    }

    private func page(_ w: Watch) -> some View {
        Page {
            VStack(spacing: 6) {
                WatchPicture(watch: w, height: 210).padding(.bottom, 6)
                Text(w.name).font(.largeTitle.weight(.medium)).multilineTextAlignment(.center)
                let sub = [w.brand, w.movement?.title, w.caseSize.map { "\($0.formatted()) mm" }].compactMap { $0 }.joined(separator: ", ")
                if !sub.isEmpty { Text(sub).foregroundStyle(.white.opacity(0.7)) }
                pills(w)
            }
            .frame(maxWidth: .infinity)
            tiles(w)
            if w.status == .owned {
                let on = store.wearing?.id == w.id
                Button(on ? "Take it off" : "Put it on") { if on { store.takeOff() } else { store.putOn(w.id) } }.buttonStyle(BigButton())
            }
            papers(w)
            readings(w)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Edit", systemImage: "pencil") { editing = true }
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = true }
                }
            }
        }
        .sheet(isPresented: $editing) { EditWatchView(watch: w) }
        .confirmationDialog("Delete \(w.name)?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete watch", role: .destructive) { dismiss(); store.delete([w.id]) }
        } message: { Text("Its photos, readings and wearing history will go too. This can’t be undone.") }
    }

    private func pills(_ w: Watch) -> some View {
        let list = [w.hasBox && w.hasPapers ? "Full set" : w.hasBox ? "Box" : w.hasPapers ? "Papers" : nil, w.waterResistance, w.year.map(String.init)].compactMap { $0 }
        return HStack(spacing: 6) {
            ForEach(list, id: \.self) { Text($0).font(.subheadline.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 7).background(.white.opacity(0.16), in: .capsule) }
        }
        .padding(.top, 4)
    }

    private func tiles(_ w: Watch) -> some View {
        let note = AccuracyNote(w), range = w.movement?.isQuartzRegulated == true ? 2.0 : 20.0
        return HStack(spacing: 8) {
            GaugeTile(title: "Accuracy", value: note.rate.map { "\($0.signed) s a day" } ?? "–", note: note.text, position: note.rate.map { 0.5 + $0 / (range * 2) }, white: true)
            power(w)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func power(_ w: Watch) -> some View {
        if let stops = PowerReserve.stops(w, wears: store.saved.wears), let full = w.powerReserveHours {
            let left = stops.timeIntervalSinceNow / 3600
            GaugeTile(title: "Power left", value: left > 0 ? "\(Int(left.rounded())) hours" : "Stopped",
                      note: left > 0 ? "Until \(stops.formatted(.dateTime.weekday(.abbreviated).hour().minute()))" : "Needs winding", position: left / full)
        } else {
            let days = store.daysThisYear(w.id), top = store.owned.map { store.daysThisYear($0.id) }.max() ?? 0
            GaugeTile(title: "Worn this year", value: days == 1 ? "1 day" : "\(days) days", note: days > 0 && days == top ? "Your most worn" : " ", position: top > 0 ? Double(days) / Double(top) : 0)
        }
    }

    private func papers(_ w: Watch) -> some View {
        var rows: [(icon: String, title: String, text: String)] = []
        func add(_ icon: String, _ title: String, _ text: String?) { if let text, !text.isEmpty { rows.append((icon, title, text)) } }
        let price = w.price.map(store.money)
        add("tag", "Bought", [price, w.purchased?.text].compactMap { $0 }.joined(separator: ", "))
        add("storefront", "From", w.seller)
        add("chart.line.uptrend.xyaxis", "Worth now", w.latestValue.map { store.money($0.value) })
        add("wrench.adjustable", "Next service", w.nextService.map { $0.date < .now ? "Due since \($0.text)" : $0.text })
        add("checkmark.shield", "Warranty until", w.warrantyUntil?.text)
        add("number", "Reference", w.reference)
        add("heart.text.square", "Its story", w.story)
        add("person", "To be left to", w.leaveTo)
        add("note.text", "Notes", w.notes)
        return VStack(alignment: .leading, spacing: 14) {
            Text("Its papers").font(.title3.weight(.medium))
            if rows.isEmpty { Text("Add what you paid, where it came from and its story, and it’ll be kept here.").opacity(0.9) }
            ForEach(rows.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: rows[i].icon).frame(width: 42, height: 42).background(.black.opacity(0.35), in: .circle).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) { Text(rows[i].title).font(.footnote).opacity(0.85); Text(rows[i].text).fontWeight(.medium) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 20).padding(.top, 34).padding(.bottom, 24).frame(maxWidth: .infinity, alignment: .leading)
        .background { NotchedPanel().fill(LinearGradient(colors: look.glow, startPoint: .topLeading, endPoint: .bottomTrailing)) }
        .overlay(alignment: .top) { Capsule().fill(.white.opacity(0.4)).frame(width: 36, height: 4).padding(.top, 8) }
        .padding(.top, 6)
    }

    @ViewBuilder private func readings(_ w: Watch) -> some View {
        let recent = w.readings.sorted { $0.at > $1.at }.prefix(12)
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Time checks").font(.title3.weight(.medium)).padding(.bottom, 6)
                ForEach(recent) { r in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(describe(r))
                            Text(r.at.formatted(.dateTime.day().month().hour().minute()) + (r.synced == false ? ", phone’s own clock" : "")).font(.footnote).opacity(0.75)
                        }
                        Spacer()
                        Menu("Options", systemImage: "ellipsis") { Button("Delete this check", systemImage: "trash", role: .destructive) { store.deleteReading(r.id, from: w.id) } }
                            .labelStyle(.iconOnly).frame(width: 44, height: 44).foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(.vertical, 5)
                }
            }
            .card()
        }
    }
    private func describe(_ r: Reading) -> String {
        switch r.source {
        case .manual(_, true): "Set to the exact time"
        case .manual(let o, _): abs(o) < 0.05 ? "Spot on" : "\(abs(o).formatted(.number.precision(.fractionLength(1)))) seconds \(o > 0 ? "fast" : "slow")"
        case .timegrapher(let t): "Timegrapher: \(t.rate.signed) s a day"
        }
    }
}
