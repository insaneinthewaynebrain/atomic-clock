import Foundation

/// Reads the web app's "Export everything" file, so nobody has to type their collection in again.
public struct WebBackup: Sendable {
    public enum Problem: Error, Equatable { case notABackup }

    public var exportedAt: String?
    public var watches: [Watch]
    public var wears: [Wear]
    public var ownerName: String?
    public var currency: String
    /// Photo or document ID → "data:image/jpeg;base64,…". Decode one at a time with `file(_:)`.
    var files: [String: String]

    /// Photos and documents the watches mention that aren't in the file. Tell the user; never import silently short.
    public var missingFileIDs: Set<String> { watches.reduce(into: Set()) { $0.formUnion($1.fileIDs) }.subtracting(files.keys) }
    /// Filled-in watch fields this importer doesn't carry over, so a new web field can't vanish unnoticed.
    public var ignoredFields: Set<String> = []
    public var fileIDs: Set<String> { Set(files.keys) }

    public func file(_ id: String) -> (type: String, data: Data)? {
        guard let url = files[id], url.hasPrefix("data:"), let comma = url.firstIndex(of: ","),
              let data = Data(base64Encoded: String(url[url.index(after: comma)...])) else { return nil }
        return (String(url[url.index(url.startIndex, offsetBy: 5)..<comma].prefix { $0 != ";" }), data)
    }

    public init(_ json: Data) throws {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: json) else { throw Problem.notABackup }
        let d = root["app"].text == "atomic-clock" ? root["data"] : root
        guard case .array(let list) = d["watches"] else { throw Problem.notABackup }
        exportedAt = root["exportedAt"].text
        ownerName = d["ownerName"].text
        currency = d["money"].text ?? "GBP"
        files = root["photos"].fields.compactMapValues(\.text)
        var ignored = Set<String>()
        watches = list.enumerated().compactMap { i, w in
            guard case .object(let o) = w else { return nil }
            ignored.formUnion(o.filter { !$0.value.isEmpty && !Self.known.contains($0.key) }.keys)
            // Backups older than version 61 also hold these in an earlier shape that isn't read here.
            for (old, new) in [("places", "locations"), ("galleries", "galleryList"), ("value", "valueHistory")] {
                if !w[old].isEmpty, w[new] == .null { ignored.insert(old) }
            }
            return Self.watch(w, index: i)
        }
        wears = d["wear"].items.compactMap { e in
            guard let id = e["id"].text, let w = e["watchId"].text, let on = e["on"].moment else { return nil }
            return Wear(id: id, watchID: w, on: on, off: e["off"].moment)
        }
        ignoredFields = ignored
    }

    static let known: Set<String> = Set("""
    id name status brand model reference nickname year serial movement calibre bph powerReserve jewels caseSize thickness lugWidth
    caseMaterial crystal dial strap waterResistance features categories purchaseDate purchasePrice sellerType boughtFrom sellerAddress
    sellerContact box papers condition value targetPrice soldDate soldPrice soldTo lastService serviceInterval warrantyUntil batteryChanged
    batteryInterval howAcquired whyBought fromWho occasion story notes willStatus willTo willNote added woundAt face faceShape photos
    photoMeta galleryList locations insPhotos insurance insDocs readings valueHistory valueDate runs timegrapher places galleries featuresTouched
    fDate fDay fGmt fChrono fPowerInd chronometer
    """.split(whereSeparator: \.isWhitespace).map(String.init))

    static func watch(_ j: JSONValue, index: Int) -> Watch {
        let joined = [j["brand"].text, j["model"].text].compactMap { $0 }.joined(separator: " ")
        var w = Watch(id: j["id"].text ?? "imported-\(index)", name: j["name"].text ?? (joined.isEmpty ? "Watch" : joined))
        w.status = j["status"].text.flatMap(WatchStatus.init) ?? .owned
        w.brand = j["brand"].text; w.model = j["model"].text; w.reference = j["reference"].text; w.nickname = j["nickname"].text
        w.year = j["year"].int; w.serial = j["serial"].text
        w.movement = j["movement"].text.map { Movement(rawValue: $0) ?? .other }; w.calibre = j["calibre"].text
        w.beatsPerHour = j["bph"].int; w.powerReserveHours = j["powerReserve"].double; w.jewels = j["jewels"].int
        w.caseSize = j["caseSize"].double; w.thickness = j["thickness"].double; w.lugWidth = j["lugWidth"].double
        w.caseMaterial = j["caseMaterial"].text; w.crystal = j["crystal"].text; w.dial = j["dial"].text
        w.strap = j["strap"].text; w.waterResistance = j["waterResistance"].text
        w.features = j["features"].items.compactMap(\.text)
        for (old, new) in [("fDate", "date"), ("fDay", "dayDate"), ("fGmt", "gmt"), ("fChrono", "chronograph"), ("fPowerInd", "powerReserveInd"), ("chronometer", "chronometer")]
        where j[old].flag && !j["featuresTouched"].flag && !w.features.contains(new) { w.features.append(new) }
        w.categories = j["categories"].items.compactMap(\.text)
        w.purchased = j["purchaseDate"].day; w.price = j["purchasePrice"].double; w.sellerType = j["sellerType"].text
        w.seller = j["boughtFrom"].text; w.sellerAddress = j["sellerAddress"].text; w.sellerContact = j["sellerContact"].text
        w.hasBox = j["box"].flag; w.hasPapers = j["papers"].flag; w.condition = j["condition"].text
        w.targetPrice = j["targetPrice"].double; w.sold = j["soldDate"].day; w.soldPrice = j["soldPrice"].double; w.soldTo = j["soldTo"].text
        w.lastService = j["lastService"].day; w.serviceEveryYears = j["serviceInterval"].double; w.warrantyUntil = j["warrantyUntil"].day
        w.batteryChanged = j["batteryChanged"].day; w.batteryLastsYears = j["batteryInterval"].double
        w.howAcquired = j["howAcquired"].text; w.whyBought = j["whyBought"].text; w.fromWho = j["fromWho"].text
        w.occasion = j["occasion"].text; w.story = j["story"].text; w.notes = j["notes"].text
        w.inWill = j["willStatus"].text; w.leaveTo = j["willTo"].text; w.legacyNote = j["willNote"].text
        w.added = j["added"].moment; w.lastWound = j["woundAt"].moment
        w.faceID = j["face"].text; w.faceShape = j["faceShape"].text; w.photoIDs = j["photos"].items.compactMap(\.text)
        w.photoInfo = j["photoMeta"].fields.mapValues { m in
            PhotoInfo(taken: m["taken"].moment, latitude: m["lat"].double, longitude: m["lng"].double, town: m["town"].text, region: m["region"].text, note: m["note"].text)
        }
        w.galleries = j["galleryList"].items.compactMap { g in
            g["id"].text.map { Gallery(id: $0, name: g["name"].text ?? "Gallery", coverPhotoID: g["coverPhotoId"].text, photoIDs: g["photoIds"].items.compactMap(\.text)) }
        }
        w.places = j["locations"].items.enumerated().compactMap { i, p in
            guard let la = p["lat"].double, let lo = p["lng"].double else { return nil }
            return Place(id: p["id"].text ?? "\(w.id)-place-\(i)", latitude: la, longitude: lo, day: p["date"].day, name: p["placeName"].text, photoIDs: p["photoIds"].items.compactMap(\.text))
        }
        w.insurancePhotos = j["insPhotos"].fields.compactMapValues(\.text)
        w.insurance = j["insurance"].fields.compactMapValues(\.text)
        w.documents = j["insDocs"].items.compactMap { x in
            x["photoId"].text.map { StoredDocument(id: x["id"].text ?? $0, fileID: $0, name: x["name"].text ?? "Document", added: x["added"].moment) }
        }
        if case .array = j["readings"] {
            w.readings = j["readings"].items.enumerated().compactMap { i, r in reading(r, id: "\(w.id)-reading-\(i)") }
        } else { w.readings = oldReadings(j, id: w.id) }
        if case .array = j["valueHistory"] {
            w.values = j["valueHistory"].items.enumerated().compactMap { i, v in
                guard let d = v["date"].day, let n = v["value"].double else { return nil }
                return ValueEntry(id: v["id"].text ?? "\(w.id)-value-\(i)", day: d, value: n, note: v["note"].text)
            }
        }
        return w
    }

    static func result(_ g: JSONValue) -> TimegrapherResult? {
        g["rate"].double.map { TimegrapherResult(rate: $0, beatError: g["beatError"].double ?? 0, bph: g["bph"].int ?? 0, confidence: g["confidence"].text ?? "Low", seconds: g["seconds"].double ?? 0) }
    }
    static func reading(_ r: JSONValue, id: String) -> Reading? {
        guard let at = r["timestamp"].moment else { return nil }
        let source: Reading.Source
        if r["source"].text == "timegrapher" { guard let x = result(r["timegrapherData"]) else { return nil }; source = .timegrapher(x) }
        else { guard let o = r["offsetSeconds"].double else { return nil }; source = .manual(offset: o, isZero: r["setToZero"].flag) }
        var synced: Bool?
        if case .bool(let b) = r["synced"] { synced = b }
        return Reading(id: r["id"].text ?? id, at: at, source: source, position: r["position"].text, synced: synced)
    }
    /// Backups from before version 61 kept manual marks in "runs" and timegrapher results in their own list.
    static func oldReadings(_ j: JSONValue, id: String) -> [Reading] {
        var out: [Reading] = []
        for (n, run) in j["runs"].items.enumerated() {
            let marks = run["readings"].items.filter { $0["t"].double != nil && $0["offset"].double != nil }.sorted { $0["t"].double! < $1["t"].double! }
            for (i, r) in marks.enumerated() {
                out.append(Reading(id: r["id"].text ?? "\(id)-run-\(n)-\(i)", at: r["t"].moment!, source: .manual(offset: r["offset"].double!, isZero: i == 0), position: r["pos"].text, synced: nil))
            }
        }
        for (i, x) in j["timegrapher"].items.enumerated() {
            guard let at = x["t"].moment, let r = result(x) else { continue }
            out.append(Reading(id: "\(id)-tg-\(i)", at: at, source: .timegrapher(r)))
        }
        return out.sorted { $0.at < $1.at }
    }
}
