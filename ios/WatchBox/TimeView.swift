import SwiftUI
import WatchCore

struct TimeView: View {
    @Environment(Store.self) private var store
    @Environment(TrueTime.self) private var clock
    @Environment(\.look) private var look
    @State private var chosen: String?
    @State private var tapped: Date?
    @State private var done = 0

    private var watch: Watch? { chosen.flatMap(store.watch) ?? store.wearing ?? store.owned.first }

    var body: some View {
        Page(glowing: true) {
            VStack(spacing: 4) {
                Text("Set your watch").font(.largeTitle.weight(.medium))
                Text("Push the crown in at zero").opacity(0.8)
            }
            .frame(maxWidth: .infinity)
            TimelineView(.animation(minimumInterval: 1 / 20)) { _ in dial(clock.now) }
            if let w = watch {
                Menu {
                    ForEach(store.owned) { o in Button(o.name) { chosen = o.id } }
                } label: {
                    HStack(spacing: 12) {
                        WatchPicture(watch: w, height: 52)
                        VStack(alignment: .leading) { Text("Checking").font(.footnote).opacity(0.8); Text(w.name).font(.headline) }
                        Spacer(); Image(systemName: "chevron.up.chevron.down").opacity(0.7)
                    }
                    .card(12)
                }
                .foregroundStyle(.white)
                Button("Tap when its second hand is at 12") { tapped = clock.now }.buttonStyle(BigButton())
                Button("I’ve just set it to the exact time") {
                    store.addReading(Reading(id: UUID().uuidString, at: clock.now, source: .manual(offset: 0, isZero: true), synced: clock.isExact), to: w.id)
                    done += 1
                }
                .buttonStyle(BigButton(quiet: true)).sensoryFeedback(.success, trigger: done)
                if done > 0 { Text("Saved. Check it again tomorrow to see how it’s running.").font(.subheadline).foregroundStyle(look.accent).frame(maxWidth: .infinity) }
            } else { Text("Add a watch first, then you can check it here.").opacity(0.8).frame(maxWidth: .infinity) }
        }
        .onChange(of: watch?.id) { done = 0 }
        .sheet(item: $tapped) { at in if let w = watch { CheckResultView(watch: w, at: at, synced: clock.isExact) } }
    }

    private func dial(_ now: Date) -> some View {
        let second = now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60), left = Int((60 - second).rounded(.up))
        let next = now.addingTimeInterval(60 - second)
        return VStack(spacing: 18) {
            ZStack {
                Canvas { g, size in
                    g.translateBy(x: size.width / 2, y: size.height / 2)
                    let r = min(size.width, size.height) / 2 - 3
                    for i in 0..<60 {
                        var t = g; t.rotate(by: .degrees(Double(i) * 6))
                        let lit = Double(i) <= second
                        t.stroke(Path { $0.move(to: .init(x: 0, y: -r)); $0.addLine(to: .init(x: 0, y: -r + (i % 5 == 0 ? 27 : 17))) },
                                 with: .color(lit ? look.accent : .white.opacity(0.28)), style: .init(lineWidth: 3.2, lineCap: .round))
                    }
                }
                VStack(spacing: 0) {
                    Text("\(left)").font(.system(size: 96, weight: .light)).monospacedDigit()
                    Text("seconds to \(next.formatted(date: .omitted, time: .shortened))")
                }
            }
            .frame(height: 256)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(status).font(.subheadline)
                    Text(now.formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).second(.twoDigits))).font(.system(size: 38, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer()
                Image(systemName: clock.isExact ? "checkmark.circle.fill" : "wifi.slash").font(.title2)
            }
            .foregroundStyle(look.onAccent).padding(18).background(look.fill, in: .rect(cornerRadius: 28))
        }
        .accessibilityElement(children: .combine)
    }
    private var status: String {
        switch clock.state {
        case .checking: "Checking the exact time"
        case .exact(let u): u < 0.1 ? "Exact time" : "Exact time, within \(((u * 10).rounded(.up) / 10).formatted()) s"
        case .phoneOnly: "Your iPhone’s own clock"
        }
    }
}

extension Date: @retroactive Identifiable { public var id: TimeInterval { timeIntervalSinceReferenceDate } }

/// Shows what the tap measured before anything is saved.
private struct CheckResultView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var watch: Watch, at: Date, synced: Bool
    @State private var minutes = 0

    private var offset: Double {
        // The watch showed a whole minute. The nearest true minute says how far out it is.
        let s = at.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
        return (s < 30 ? -s : 60 - s) + Double(minutes * 60)
    }
    var body: some View {
        VStack(spacing: 16) {
            Text(watch.name).font(.headline)
            Text(abs(offset).formatted(.number.precision(.fractionLength(1)))).font(.system(size: 76, weight: .light)).monospacedDigit()
            Text(abs(offset) < 0.05 ? "Spot on" : offset > 0 ? "seconds fast" : "seconds slow").foregroundStyle(look.accent).fontWeight(.medium)
            Stepper("Whole minutes out: \(minutes)", value: $minutes, in: -30...30).card()
            Button("Save this check") {
                store.addReading(Reading(id: UUID().uuidString, at: at, source: .manual(offset: offset, isZero: false), synced: synced), to: watch.id)
                dismiss()
            }
            .buttonStyle(BigButton())
            Button("Try again") { dismiss() }.frame(minHeight: 44)
        }
        .padding(24).presentationDetents([.medium, .large])
    }
}
