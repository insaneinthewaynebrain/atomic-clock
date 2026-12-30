import Foundation

/// How fast the microphone's own clock runs. A phone's audio clock is only as good as its crystal, and every
/// 1 part per million it is out adds 0.086 s/day to a watch's reading. Comparing it with network time removes that.
public struct AudioClock: Sendable, Equatable {
    /// Parts per million the audio clock gains on true time. 0 means "not calibrated".
    public var ppm: Double
    /// How far `ppm` could be out, given the scatter of the samples (two standard errors).
    public var uncertainty: Double?
    public init(ppm: Double, uncertainty: Double? = nil) { (self.ppm, self.uncertainty) = (ppm, uncertainty) }
    public static let uncalibrated = AudioClock(ppm: 0)

    /// Fits a straight line through (audio time, true time) pairs, both in seconds.
    public init?(samples: [(audio: Double, true: Double)]) {
        guard samples.count >= 3, let first = samples.first else { return nil }
        let n = Double(samples.count)
        let xs = samples.map { $0.true - first.true }, ys = samples.map { ($0.audio - first.audio) - ($0.true - first.true) }
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return nil }
        let slope = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / sxx
        let rss = zip(xs, ys).reduce(0) { s, p in let r = p.1 - my - slope * (p.0 - mx); return s + r * r }
        self.init(ppm: slope * 1e6, uncertainty: 2 * (rss / (n - 2) / sxx).squareRoot() * 1e6)
    }
    public var secondsPerDay: Double { ppm * 86400 / 1e6 }
}

/// Turns the moments a watch ticked into its rate and beat error. Ported from the web app's js/timegrapher.js.
public enum Timegrapher {
    public struct Result: Sendable, Equatable {
        public enum Confidence: String, Sendable { case high = "High", medium = "Medium", low = "Low" }
        public var rate: Double          // seconds a day, + is fast
        public var beatError: Double     // milliseconds
        public var bph: Int
        public var share: Double         // of beats heard
        public var jitter: Double        // milliseconds
        public var confidence: Confidence
    }
    public static let commonRates = [18000, 19800, 21600, 25200, 28800, 36000]

    public static func beatRate(_ ticks: [Double]) -> Int? {
        guard ticks.count >= 6 else { return nil }
        let gaps = zip(ticks.dropFirst(), ticks).map(-).sorted()
        let guess = 3600 / gaps[gaps.count / 2]
        return commonRates.min { abs(Double($0) - guess) < abs(Double($1) - guess) }
    }

    /// Numbers each sound by beat, following the watch as it drifts so long runs don't slip a beat.
    static func number(_ ticks: [Double], period T: Double) -> [(n: Int, t: Double)] {
        guard let t0 = ticks.first else { return [] }
        let tolerance = max(0.003, T * 0.04)
        var ref = 0.0, misses = 0, recent: [Double] = [], out: [(n: Int, t: Double)] = []
        for t in ticks {
            let x = t - t0, n = ((x - ref) / T).rounded(), off = x - n * T
            if abs(off - ref) < tolerance {
                recent.append(off); if recent.count > 7 { recent.removeFirst() }
                ref = recent.sorted()[recent.count / 2]; misses = 0
            } else {
                misses += 1
                if misses > 20 { ref = off; recent = [off]; misses = 0 }
            }
            out.append((Int(n), t))
        }
        return out
    }

    private struct Line { var a: Double, b: Double, c: Double
        func miss(_ n: Int, _ t: Double) -> Double { t - (a + b * Double(n) + (n & 1 == 1 ? c : 0)) } }

    /// Least squares for t = a + b·n + c·(odd beat): b is the true beat, c the gap between tick and tock.
    private static func fit(_ rows: [(n: Int, t: Double)]) -> Line? {
        var sn = 0.0, st = 0.0, snn = 0.0, snt = 0.0, sp = 0.0, spn = 0.0, spt = 0.0
        // Times are taken from the first row: a long recording's clock would otherwise swamp the small differences.
        let t0 = rows[0].t
        for r in rows {
            let n = Double(r.n), t = r.t - t0, p = r.n & 1 == 1 ? 1.0 : 0
            sn += n; st += t; snn += n * n; snt += n * t; sp += p; spn += p * n; spt += p * t
        }
        let A = [[Double(rows.count), sn, sp], [sn, snn, spn], [sp, spn, sp]], B = [st, snt, spt]
        func det(_ m: [[Double]]) -> Double {
            let x = m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
            let y = m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
            let z = m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
            return x - y + z
        }
        let d = det(A)
        guard abs(d) > 1e-12 else { return nil }
        let s = (0..<3).map { k in det((0..<3).map { i in (0..<3).map { j in j == k ? B[i] : A[i][j] } }) / d }
        return Line(a: s[0] + t0, b: s[1], c: s[2])
    }

    public static func analyse(_ ticks: [Double], bph: Int, clock: AudioClock = .uncalibrated) -> Result? {
        guard bph > 0, ticks.count >= 8 else { return nil }
        let T = 3600 / Double(bph)
        var rows = number(ticks, period: T)
        let all = rows
        var line = Line(a: ticks[0], b: T, c: 0)
        for pass in 0..<3 {
            // Keep the sound nearest each beat, then drop those well off it: noise lands anywhere, a watch doesn't.
            var best: [Int: Double] = [:]
            for r in all where best[r.n].map({ abs(line.miss(r.n, r.t)) < abs(line.miss(r.n, $0)) }) ?? true { best[r.n] = r.t }
            rows = best.map { ($0.key, $0.value) }.sorted { $0.n < $1.n }
            if pass > 0 {
                let misses = rows.map { abs(line.miss($0.n, $0.t)) }.sorted()
                let limit = max(0.0006, misses[misses.count / 2] * 4)
                rows = rows.filter { abs(line.miss($0.n, $0.t)) <= limit }
            }
            guard rows.count >= 8, let next = fit(rows) else { return nil }
            line = next
        }
        let spread = (rows.reduce(0) { let m = line.miss($1.n, $1.t); return $0 + m * m } / Double(rows.count)).squareRoot()
        let share = Double(rows.count) / Double(rows.last!.n - rows.first!.n + 1)
        let score = min(1, share) * max(0, 1 - spread / 0.0015)
        let trueBeat = line.b / (1 + clock.ppm / 1e6)
        return Result(rate: (T / trueBeat - 1) * 86400, beatError: abs(line.c) * 1000, bph: bph, share: share, jitter: spread * 1000,
                      confidence: score > 0.7 ? .high : score > 0.4 ? .medium : .low)
    }
}
