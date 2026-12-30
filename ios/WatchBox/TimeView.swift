import SwiftUI
import WatchCore

struct TimeView: View {
    @Environment(Store.self) private var store
    @Environment(TrueTime.self) private var clock
    @Environment(\.look) private var look
    private enum Job: Hashable { case check, set }
    @State private var job = Job.check
    @State private var chosen: String?
    @State private var tapped: Date?
    @State private var done = 0

    private var watch: Watch? { chosen.flatMap(store.watch) ?? store.wearing ?? store.owned.first }

    var body: some View {
        Page(glowing: true) {
            if let w = watch {
                Picker("What to do", selection: $job) { Text("Check a watch").tag(Job.check); Text("Set a watch").tag(Job.set) }.pickerStyle(.segmented)
                TimelineView(.animation(minimumInterval: 1 / 20)) { _ in dial(clock.now, w) }
                Text(job == .check ? "Watch its second hand. Tap the button the moment it reaches 12." : "Pull the crown out and set the hands to the time below the countdown. Push it in at zero.")
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                if job == .check { Button("It’s at 12 now") { tapped = clock.now }.buttonStyle(BigButton()) }
                else {
                    Button("I’ve set it") {
                        store.addReading(Reading(id: UUID().uuidString, at: clock.now, source: .manual(offset: 0, isZero: true), synced: clock.isExact), to: w.id)
                        done += 1
                    }
                    .buttonStyle(BigButton()).sensoryFeedback(.success, trigger: done)
                    if done > 0 { Text("Saved. Check it again tomorrow to see how it’s running.").font(.subheadline).foregroundStyle(look.accent).multilineTextAlignment(.center).frame(maxWidth: .infinity) }
                }
                Menu { ForEach(store.owned) { o in Button(o.name) { chosen = o.id } } } label: {
                    HStack(spacing: 12) {
                        WatchPicture(watch: w, size: 46)
                        Text(w.name).font(.headline).lineLimit(1)
                        Spacer(); Text("Change watch").font(.subheadline).foregroundStyle(look.accent)
                    }
                    .card(12)
                }
                .foregroundStyle(.white)
            } else { Text("Add a watch first, then you can check it here.").opacity(0.8).padding(.vertical, 60).frame(maxWidth: .infinity) }
        }
        .navigationTitle("Time check").navigationBarTitleDisplayMode(.inline)
        .onChange(of: watch?.id) { done = 0 }
        .onChange(of: job) { done = 0 }
        .sheet(item: $tapped) { at in if let w = watch { CheckResultView(watch: w, at: at, synced: clock.isExact) } }
    }

    private func dial(_ now: Date, _ w: Watch) -> some View {
        let second = now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60), left = Int((60 - second).rounded(.up))
        let next = now.addingTimeInterval(60 - second)
        return VStack(spacing: 10) {
            ZStack {
                Canvas { g, size in
                    g.translateBy(x: size.width / 2, y: size.height / 2)
                    let r = min(size.width, size.height) / 2 - 3
                    for i in 0..<60 {
                        var t = g; t.rotate(by: .degrees(Double(i) * 6))
                        t.stroke(Path { $0.move(to: .init(x: 0, y: -r)); $0.addLine(to: .init(x: 0, y: -r + (i % 5 == 0 ? 22 : 13))) },
                                 with: .color(Double(i) <= second ? look.accent : .white.opacity(0.28)), style: .init(lineWidth: 3, lineCap: .round))
                    }
                }
                if job == .check { WatchPicture(watch: w, size: 206) } else {
                    VStack(spacing: 0) {
                        Text("\(left)").font(.system(size: 96, weight: .light)).monospacedDigit()
                        Text("Set hands to \(next.formatted(date: .omitted, time: .shortened))").font(.subheadline)
                    }
                }
            }
            .frame(height: 266)
            Text(now.formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).second(.twoDigits)))
                .font(.system(size: 46, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Label(status, systemImage: clock.isExact ? "checkmark.circle.fill" : "wifi.slash").font(.subheadline).foregroundStyle(look.accent)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
    private var status: String {
        switch clock.state {
        case .checking: "Checking the exact time"
        case .exact(let u): u < 0.1 ? "Exact time, from Apple’s time server" : "Exact time, within \(((u * 10).rounded(.up) / 10).formatted()) s"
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
            Stepper("Extra minutes out: \(minutes)", value: $minutes, in: -30...30).card()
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
