import Foundation
import Testing
@testable import WatchCore

private func fixture(_ name: String) throws -> Data {
    try Data(contentsOf: #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: "json")))
}
private func answers() throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: fixture("web-answers")) }
private func calendar(_ zone: String) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!; return c }
private func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

@Suite struct MatchesTheWebApp {
    @Test func backupComesAcross() throws {
        let b = try WebBackup(fixture("web-backup"))
        let w = try #require(b.watches.first)
        #expect(b.watches.count == 2 && b.wears.count == 2 && b.ignoredFields.isEmpty)
        #expect(w.name == "Sample Diver" && w.faceShape == "square" && w.hasBox && !w.hasPapers && w.powerReserveHours == 70)
        #expect(w.purchased == CalendarDay("2024-01-01") && w.values.map(\.value) == [3500, 3400] && w.latestValue?.value == 3400)
        #expect(w.readings.count == 8 && w.galleries.count == 5 && w.places.first?.name == "London, England")
        #expect(w.insurance == ["insurer": "Example", "sumInsured": "4000"])
        #expect(b.watches[1].status == .sold && b.watches[1].sold == CalendarDay("2025-03-30"))
    }
    @Test func filesAreReadableAndMissingOnesReported() throws {
        let b = try WebBackup(fixture("web-backup")), w = b.watches[0]
        #expect(b.missingFileIDs == ["gone"])
        let face = try #require(b.file(w.faceID ?? "")), doc = try #require(b.file(w.documents[0].fileID))
        #expect(face.type == "image/jpeg" && face.data.prefix(2) == Data([0xFF, 0xD8]))
        #expect(doc.type == "application/pdf" && String(decoding: doc.data, as: UTF8.self) == "%PDF-1.4 test")
    }
    @Test func accuracy() throws {
        let a = try answers(), s = AccuracySummary(try WebBackup(fixture("web-backup")).watches[0].readings)
        #expect(abs(s.overallRate! - a["overall"].double!) < 1e-9 && abs(s.currentRate! - a["current"].double!) < 1e-9)
        #expect(abs(s.daysMeasured - a["days"].double!) < 1e-9)
        let mine = s.runs.flatMap(\.steps).map(\.rate), web = a["rates"].items.map(\.double)
        #expect(mine.count == web.count)
        for (m, w) in zip(mine, web) { #expect((m == nil) == (w == nil) && abs((m ?? 0) - (w ?? 0)) < 1e-9) }
    }
    @Test func powerReserveAndService() throws {
        let a = try answers(), b = try WebBackup(fixture("web-backup"))
        #expect(PowerReserve.stops(b.watches[0], wears: b.wears) == a["stopsAt"].moment)
        let due = try #require(a["nextService"].moment)
        #expect(b.watches[0].nextService == CalendarDay(due, calendar: calendar("UTC")))
    }
    @Test func timegrapher() throws {
        for t in try answers()["trains"].items {
            let ticks = t["ticks"].items.compactMap(\.double), bph = t["bph"].int!, web = t["web"]
            let r = try #require(Timegrapher.analyse(ticks, bph: bph))
            #expect(abs(r.rate - web["rate"].double!) < 0.01 && abs(r.beatError - web["beatError"].double!) < 0.001 && r.confidence.rawValue == web["confidence"].text)
            #expect(abs(r.rate - t["trueRate"].double!) < 0.2 && abs(r.beatError - t["trueBeatError"].double!) < 0.1)
            #expect(Timegrapher.beatRate(ticks) == bph)
        }
    }
}

@Suite struct FixesOverTheWebApp {
    @Test func purchaseDatesDoNotMoveWithTheTimeZone() {
        #expect(CalendarDay("2024-01-01")?.description == "2024-01-01")
        #expect(CalendarDay("2023-02-29") == nil && CalendarDay("nonsense") == nil && CalendarDay("2024-13-01") == nil)
        #expect(CalendarDay("2024-02-29")!.adding(months: 12) == CalendarDay("2025-02-28"))
        #expect(CalendarDay("2025-03-01")!.serial - CalendarDay("2024-03-01")!.serial == 365 && CalendarDay("1970-01-01")!.serial == 0)
    }
    @Test func aPhoneClockErrorIsRemoved() throws {
        // A perfect watch heard by a phone whose audio clock gains 20 parts per million looks 1.7 s/day slow.
        let ticks = (0..<960).map { 5 + Double($0) * 0.125 * (1 + 20e-6) }
        let raw = try #require(Timegrapher.analyse(ticks, bph: 28800))
        #expect(abs(raw.rate + 1.728) < 0.01)
        // Ten minutes of comparisons, each up to 5 ms out.
        let noise = [3.0, -5, 1, 4, -2, 0, 5, -4, 2, -1]
        let clock = try #require(AudioClock(samples: (0..<60).map { i in let t = Double(i) * 10; return (audio: t * (1 + 20e-6) + noise[i % 10] / 1000, true: t) }))
        #expect(abs(clock.ppm - 20) < clock.uncertainty!)
        let corrected = try #require(Timegrapher.analyse(ticks, bph: 28800, clock: clock))
        #expect(abs(corrected.rate) < 0.5)
        #expect(AudioClock(samples: [(0, 0), (1, 1)]) == nil)
    }
    @Test func quartzIsJudgedAsQuartz() {
        #expect(AccuracySummary.health(rate: 10, movement: .quartz) == .outOfRange && AccuracySummary.health(rate: 10, movement: .automatic) == .normal)
        #expect(AccuracySummary.health(rate: nil, movement: .quartz) == .unknown)
    }
    @Test func wearAcrossClockChangesAndForgottenWear() {
        let london = calendar("Europe/London"), wear = Wear(id: "1", watchID: "a", on: at("2026-03-28T20:00:00Z"), off: at("2026-03-30T08:00:00Z"))
        let s = WearSummary([wear], watchID: "a", from: .distantPast, to: .distantFuture, now: at("2026-04-01T00:00:00Z"), calendar: london)
        #expect(s.days == Set(["2026-03-28", "2026-03-29", "2026-03-30"].map { CalendarDay($0)! }) && s.hours == 36)
        let open = Wear(id: "2", watchID: "a", on: at("2026-04-01T08:00:00Z"), off: nil)
        #expect(!open.looksForgotten(now: at("2026-04-01T22:00:00Z")) && open.looksForgotten(now: at("2026-04-13T08:00:00Z")))
    }
    @Test func badAndOldFiles() throws {
        #expect(throws: WebBackup.Problem.notABackup) { try WebBackup(Data("{}".utf8)) }
        #expect(throws: WebBackup.Problem.notABackup) { try WebBackup(Data("not json".utf8)) }
        let old = try WebBackup(Data(#"{"watches":[{"id":"x","brand":"A","model":"B","newThing":"kept?","galleries":{"wrist":[{"id":"p"}]},"runs":[{"readings":[{"t":0,"offset":0},{"t":86400000,"offset":"3"}]}]}]}"#.utf8))
        #expect(old.watches[0].name == "A B" && AccuracySummary(old.watches[0].readings).overallRate == 3)
        #expect(old.ignoredFields == ["newThing", "galleries"])
    }
}
