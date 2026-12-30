import Foundation
import Network

/// The exact time, checked against Apple's time servers rather than trusted from the phone's own clock.
@Observable final class TrueTime {
    enum State: Equatable { case checking, exact(uncertainty: Double), phoneOnly }
    private(set) var state = State.checking
    /// Counted on a clock that can't be changed in Settings, so altering the phone's time doesn't move it.
    private var anchor: (date: Date, at: ContinuousClock.Instant)?
    @ObservationIgnored private var busy = false

    var isExact: Bool { if case .exact = state { true } else { false } }
    var now: Date {
        guard let anchor else { return .now }
        let d = anchor.at.duration(to: .now).components
        return anchor.date.addingTimeInterval(Double(d.seconds) + Double(d.attoseconds) / 1e18)
    }

    func sync() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        var best: SNTP.Answer?
        for _ in 0..<4 {
            if let a = await SNTP.ask("time.apple.com"), a.delay < best?.delay ?? .infinity { best = a }
        }
        if let best { anchor = (best.date, best.at); state = .exact(uncertainty: best.delay / 2) }
        else if anchor == nil { state = .phoneOnly }
    }
}

enum SNTP {
    /// `date` was the true time at the moment `at`, give or take half of `delay`.
    struct Answer: Sendable { var date: Date; var at: ContinuousClock.Instant; var delay: Double }

    nonisolated static func ask(_ host: String) async -> Answer? {
        let link = NWConnection(host: .init(host), port: 123, using: .udp)
        defer { link.cancel() }
        return await withTaskGroup(of: Answer?.self) { group in
            group.addTask { await exchange(link) }
            group.addTask { try? await Task.sleep(for: .seconds(3)); link.cancel(); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private nonisolated static func exchange(_ link: NWConnection) async -> Answer? {
        link.start(queue: .global(qos: .userInitiated))
        var packet = Data(count: 48)
        packet[0] = 0x23 // version 4, asking as a client
        let sent = ContinuousClock.now
        let ok = await withCheckedContinuation { c in
            link.send(content: packet, completion: .contentProcessed { c.resume(returning: $0 == nil) })
        }
        guard ok else { return nil }
        let reply: Data? = await withCheckedContinuation { c in link.receiveMessage { data, _, _, _ in c.resume(returning: data) } }
        let received = ContinuousClock.now
        guard let reply, let t = read(Array(reply)) else { return nil }
        let trip = sent.duration(to: received).components
        let delay = max(0, Double(trip.seconds) + Double(trip.attoseconds) / 1e18 - t.sent.timeIntervalSince(t.received))
        return Answer(date: t.sent.addingTimeInterval(delay / 2), at: received, delay: delay)
    }

    nonisolated static func read(_ b: [UInt8]) -> (received: Date, sent: Date)? {
        guard b.count >= 48, b[0] & 7 == 4, b[0] >> 6 != 3, (1...15).contains(b[1]) else { return nil }
        func stamp(_ i: Int) -> Date {
            let n = b[i..<i + 8].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
            var s = Double(n >> 32)
            if n >> 63 == 0 { s += 4_294_967_296 } // the counter starts again in February 2036
            return Date(timeIntervalSince1970: s - 2_208_988_800 + Double(n & 0xFFFF_FFFF) / 4_294_967_296)
        }
        return (stamp(32), stamp(40))
    }
}
