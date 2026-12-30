import SwiftUI
import UIKit
import WatchCore

/// Everything the owner has told the app. One small file for the records, and one file per photo or document.
@Observable final class Store {
    struct Saved: Codable, Sendable {
        var watches: [Watch] = []
        var wears: [Wear] = []
        var currency = "GBP"
    }
    private(set) var saved = Saved()
    private(set) var saveFailed = false
    /// Set when the records file couldn't be read. The damaged file is kept, never overwritten.
    private(set) var damagedCopy: URL?

    #if DEBUG
    @ObservationIgnored private var testReport = ""
    #endif
    private let folder: URL
    private var file: URL { folder.appending(path: "watches.json") }
    private var pictures: URL { folder.appending(path: "Files", directoryHint: .isDirectory) }
    @ObservationIgnored private let thumbnails = NSCache<NSString, UIImage>()

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder.appending(path: "Files"), withIntermediateDirectories: true)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { saved = try JSONDecoder().decode(Saved.self, from: Data(contentsOf: file)) }
        catch {
            let copy = folder.appending(path: "watches-damaged-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: file, to: copy)
            damagedCopy = copy
        }
    }

    static func forLaunch() -> Store {
        #if DEBUG
        // Used by the automatic tests, so they never touch a real collection.
        if let test = UserDefaults.standard.string(forKey: "testData") {
            let store = Store(folder: .temporaryDirectory.appending(path: "test-\(UUID().uuidString)", directoryHint: .isDirectory))
            if test == "sample" { store.addSamples() }
            if test == "import" {
                store.addSamples() // they must give way to the real collection
                Task {
                    do { store.testReport = "\(try await store.importBackup(.documentsDirectory.appending(path: "test-import.json")))" }
                    catch { store.testReport = "failed: \(error)" }
                    let files = (try? FileManager.default.contentsOfDirectory(atPath: store.pictures.path).count) ?? -1
                    let again = Store(folder: store.folder)
                    store.testReport += " files=\(files) reopened=\(again.saved.watches.count) wears=\(again.saved.wears.count) samples=\(again.hasSamples)"
                    try? store.testReport.write(to: .documentsDirectory.appending(path: "test-report.txt"), atomically: true, encoding: .utf8)
                }
            }
            return store
        }
        #endif
        return Store(folder: .applicationSupportDirectory.appending(path: "WatchBox", directoryHint: .isDirectory))
    }

    @discardableResult func save() -> Bool {
        do { try JSONEncoder().encode(saved).write(to: file, options: .atomic); saveFailed = false }
        catch { saveFailed = true }
        return !saveFailed
    }

    // MARK: Reading

    var isEmpty: Bool { saved.watches.isEmpty }
    var owned: [Watch] { saved.watches.filter { $0.status == .owned } }
    var currentWear: Wear? { saved.wears.last { $0.off == nil } }
    var wearing: Watch? { currentWear.flatMap { watch($0.watchID) } }
    func watch(_ id: String) -> Watch? { saved.watches.first { $0.id == id } }

    func wear(_ id: String, from: Date, to: Date = .now) -> WearSummary {
        WearSummary(saved.wears, watchID: id, from: from, to: to, now: .now, calendar: .current)
    }
    /// When it last came off, or now if it's on the wrist.
    func lastWorn(_ id: String) -> Date? { saved.wears.filter { $0.watchID == id }.map { $0.off ?? .now }.max() }
    func daysThisYear(_ id: String) -> Int {
        wear(id, from: Calendar.current.dateInterval(of: .year, for: .now)!.start).days.count
    }
    /// The watch worn longest on a day, and how many hours any watch was worn.
    func worn(on day: Date) -> (watch: Watch?, hours: Double) {
        guard let span = Calendar.current.dateInterval(of: .day, for: day) else { return (nil, 0) }
        var hours: [String: Double] = [:]
        for w in saved.wears {
            let t = min(w.off ?? .now, span.end).timeIntervalSince(max(w.on, span.start))
            if t > 0 { hours[w.watchID, default: 0] += t / 3600 }
        }
        let top = hours.max { ($0.value, $0.key) < ($1.value, $1.key) }
        return (top.flatMap { watch($0.key) }, hours.values.reduce(0, +))
    }
    func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: saved.currency).precision(.fractionLength(amount == amount.rounded() ? 0 : 2)))
    }

    // MARK: Changing

    func putOn(_ id: String, at: Date = .now) {
        guard wearing?.id != id else { return }
        takeOff(at: at, saving: false)
        saved.wears.append(Wear(id: UUID().uuidString, watchID: id, on: at, off: nil))
        save()
    }
    func takeOff(at: Date = .now, saving: Bool = true) {
        for i in saved.wears.indices where saved.wears[i].off == nil { saved.wears[i].off = max(at, saved.wears[i].on) }
        if saving { save() }
    }
    func update(_ watch: Watch) {
        if let i = saved.watches.firstIndex(where: { $0.id == watch.id }) { saved.watches[i] = watch } else { saved.watches.append(watch) }
        save()
    }
    func addReading(_ reading: Reading, to id: String) {
        guard var w = watch(id) else { return }
        w.readings.append(reading); update(w)
    }
    func deleteReading(_ reading: String, from id: String) {
        guard var w = watch(id) else { return }
        w.readings.removeAll { $0.id == reading }; update(w)
    }
    func delete(_ ids: Set<String>) {
        let gone = saved.watches.filter { ids.contains($0.id) }
        saved.watches.removeAll { ids.contains($0.id) }
        saved.wears.removeAll { ids.contains($0.watchID) }
        // Only remove the pictures once the shorter list is safely stored.
        guard save() else { return }
        let stillUsed = saved.watches.reduce(into: Set<String>()) { $0.formUnion($1.fileIDs) }
        for id in gone.reduce(into: Set<String>(), { $0.formUnion($1.fileIDs) }).subtracting(stillUsed) {
            try? FileManager.default.removeItem(at: url(id))
        }
    }

    // MARK: Pictures

    /// IDs come from imported files, so never let one name a path outside the folder.
    private nonisolated static func fileName(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-_"))) ?? "file"
    }
    private func url(_ id: String) -> URL { pictures.appending(path: Self.fileName(id)) }

    func addPicture(_ data: Data) throws -> String {
        let id = UUID().uuidString
        try data.write(to: url(id), options: .atomic)
        return id
    }
    func picture(_ id: String, side: CGFloat) async -> UIImage? {
        let key = "\(id)@\(Int(side))" as NSString
        if let hit = thumbnails.object(forKey: key) { return hit }
        guard let full = UIImage(contentsOfFile: url(id).path) else { return nil }
        let scale = max(side / max(min(full.size.width, full.size.height), 1), 0.01)
        let size = CGSize(width: full.size.width * min(scale, 1), height: full.size.height * min(scale, 1))
        guard let small = await full.byPreparingThumbnail(ofSize: size) else { return full }
        thumbnails.setObject(small, forKey: key)
        return small
    }

    // MARK: Bringing the web app's collection across

    struct ImportResult: Sendable { var watches: Int; var missing: Int }

    func importBackup(_ source: URL) async throws -> ImportResult {
        let into = pictures
        let backup = try await Task.detached {
            let allowed = source.startAccessingSecurityScopedResource()
            defer { if allowed { source.stopAccessingSecurityScopedResource() } }
            let b = try WebBackup(Data(contentsOf: source))
            // Pictures first: if the phone fills up, the collection itself is still untouched.
            for id in b.fileIDs {
                if let f = b.file(id) { try f.data.write(to: into.appending(path: Store.fileName(id)), options: .atomic) }
            }
            return b
        }.value
        var next = saved
        next.watches.removeAll { $0.id.hasPrefix(Self.samplePrefix) }
        next.wears.removeAll { $0.watchID.hasPrefix(Self.samplePrefix) }
        let watchIDs = Set(backup.watches.map(\.id)), wearIDs = Set(backup.wears.map(\.id))
        next.watches = next.watches.filter { !watchIDs.contains($0.id) } + backup.watches
        next.wears = (next.wears.filter { !wearIDs.contains($0.id) } + backup.wears).sorted { $0.on < $1.on }
        next.currency = backup.currency
        let before = saved
        saved = next
        guard save() else { saved = before; throw CocoaError(.fileWriteOutOfSpace) }
        thumbnails.removeAllObjects()
        return ImportResult(watches: backup.watches.count, missing: backup.missingFileIDs.count)
    }
}
