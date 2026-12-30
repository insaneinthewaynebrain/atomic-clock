import SwiftUI
import WatchCore

struct WatchView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var id: String
    @State private var editing = false
    @State private var allChecks = false
    @State private var removing: Reading?

    var body: some View {
        Group { if let w = store.watch(id) { page(w) } else { Backdrop() } }
            .onChange(of: store.watch(id) == nil) { _, gone in if gone { dismiss() } }
    }

    private func page(_ w: Watch) -> some View {
        Page {
            VStack(spacing: 4) {
                WatchPicture(watch: w, size: 250).padding(.bottom, 14)
                Text(w.name).font(.largeTitle.weight(.semibold)).multilineTextAlignment(.center)
                let sub = [w.brand, w.movement?.title, w.caseSize.map { "\($0.formatted()) mm" }].compactMap { $0 }.joined(separator: ", ")
                if !sub.isEmpty { Text(sub).foregroundStyle(.white.opacity(0.75)) }
            }
            .frame(maxWidth: .infinity)
            if w.status == .owned {
                let on = store.wearing?.id == w.id
                Button(on ? "Take it off" : "Put it on") { if on { store.takeOff() } else { store.putOn(w.id) } }.buttonStyle(BigButton(quiet: on))
            }
            timekeeping(w)
            facts(w)
            papers(w)
            if let story = w.story, !story.isEmpty { SectionTitle("Its story"); Text(story).lineSpacing(3).card() }
            checks(w)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Edit") { editing = true } } }
        .sheet(isPresented: $editing) { EditWatchView(watch: w) }
        .confirmationDialog("Delete this time check?", isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { r in
            Button("Delete time check", role: .destructive) { store.deleteReading(r.id, from: w.id) }
        }
    }

    private func timekeeping(_ w: Watch) -> some View {
        let note = AccuracyNote(w), range = w.movement?.isQuartzRegulated == true ? 2.0 : 20.0
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Keeping time"); Spacer(); Text(note.text).font(.subheadline.weight(.semibold)).foregroundStyle(look.accent)
            }
            if let r = note.rate {
                HStack(alignment: .firstTextBaseline, spacing: 8) { Text(r.signed).font(.system(size: 46, weight: .light)).monospacedDigit(); Text("seconds a day").opacity(0.8) }
                TickGauge(position: 0.5 + r / (range * 2))
                HStack { Text("Slow"); Spacer(); Text("Exact"); Spacer(); Text("Fast") }.font(.caption).opacity(0.75).accessibilityHidden(true)
            } else { Text("Open Time check, below, to see how fast or slow it runs.").font(.subheadline).opacity(0.8).padding(.top, 2) }
        }
        .card().accessibilityElement(children: .combine)
    }

    private func facts(_ w: Watch) -> some View {
        let days = store.daysThisYear(w.id), last = store.lastWorn(w.id)
        return HStack(spacing: 10) {
            Fact(title: "Worn this year", value: days == 1 ? "1 day" : "\(days) days", note: store.wearing?.id == w.id ? "On your wrist" : last.map { "Last on \($0.formatted(.dateTime.day().month()))" })
            if let stops = PowerReserve.stops(w, wears: store.saved.wears) {
                let left = Int((stops.timeIntervalSinceNow / 3600).rounded())
                Fact(title: "Power left", value: left > 0 ? "\(left) hours" : "Stopped", note: left > 0 ? "Until \(stops.formatted(.dateTime.weekday(.abbreviated).hour().minute()))" : "Needs winding")
            } else if let s = w.nextService {
                Fact(title: "Next service", value: String(s.year), note: s.date < .now ? "Overdue" : s.date.formatted(.dateTime.month(.wide)))
            }
        }
    }

    @ViewBuilder private func papers(_ w: Watch) -> some View {
        let rows: [(String, String)] = [
            ("Bought", w.purchased?.text), ("Paid", w.price.map(store.money)), ("Bought from", w.seller), ("Worth now", w.latestValue.map { store.money($0.value) }),
            ("Comes with", w.hasBox && w.hasPapers ? "Box and papers" : w.hasBox ? "Box" : w.hasPapers ? "Papers" : nil),
            ("Reference", w.reference), ("Serial number", w.serial), ("Water resistance", w.waterResistance), ("Next service", w.nextService?.text),
            ("Warranty until", w.warrantyUntil?.text), ("To be left to", w.leaveTo), ("Notes", w.notes),
        ].compactMap { t, v in v.flatMap { $0.isEmpty ? nil : (t, $0) } }
        SectionTitle("Its papers")
        VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty {
                Text("What you paid, where it came from, its box and papers.").opacity(0.8)
                Button("Add its details") { editing = true }.frame(minHeight: 44)
            }
            ForEach(rows.indices, id: \.self) { i in
                if i > 0 { Divider().overlay(.white.opacity(0.15)) }
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(rows[i].0).opacity(0.8); Spacer(minLength: 0); Text(rows[i].1).fontWeight(.medium).multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 11).accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, rows.isEmpty ? 0 : -8).card()
    }

    @ViewBuilder private func checks(_ w: Watch) -> some View {
        let all = w.readings.sorted { $0.at > $1.at }
        if !all.isEmpty {
            SectionTitle("Time checks")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(all.prefix(allChecks ? all.count : 4)) { r in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(describe(r)).fontWeight(.medium)
                            Text(r.at.formatted(.dateTime.day().month().hour().minute()) + (r.synced == false ? ", phone’s own clock" : "")).font(.footnote).opacity(0.75)
                        }
                        Spacer()
                        Button("Delete") { removing = r }.font(.subheadline).foregroundStyle(.white.opacity(0.75)).frame(minHeight: 44)
                            .accessibilityLabel("Delete the check from \(r.at.formatted(.dateTime.day().month()))")
                    }
                    .padding(.vertical, 3)
                }
                if all.count > 4 { Button(allChecks ? "Show fewer" : "Show all \(all.count)") { allChecks.toggle() }.frame(minHeight: 44) }
            }
            .card()
        }
    }
    private func describe(_ r: Reading) -> String {
        switch r.source {
        case .manual(_, true): "Set to the exact time"
        case .manual(let o, _): abs(o) < 0.05 ? "Spot on" : "\(abs(o).formatted(.number.precision(.fractionLength(0...1)))) seconds \(o > 0 ? "fast" : "slow")"
        case .timegrapher(let t): "Timegrapher: \(t.rate.signed) s a day"
        }
    }
}
