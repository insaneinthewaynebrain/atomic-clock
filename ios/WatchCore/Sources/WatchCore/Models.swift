import Foundation

public enum WatchStatus: String, Codable, Sendable { case owned, wishlist, sold }

public enum Movement: String, Codable, Sendable, CaseIterable {
    case automatic, manual, quartz, solar, springdrive, kinetic, other
    /// Regulated by a quartz crystal, so judged in seconds a month rather than seconds a day.
    public var isQuartzRegulated: Bool { [.quartz, .solar, .springdrive, .kinetic].contains(self) }
}

public struct TimegrapherResult: Codable, Sendable, Equatable {
    public var rate: Double
    public var beatError: Double
    public var bph: Int
    public var confidence: String
    public var seconds: Double
}

/// One line in a watch's accuracy history.
public struct Reading: Codable, Sendable, Equatable, Identifiable {
    public enum Source: Codable, Sendable, Equatable {
        /// How many seconds ahead (+) or behind (−) the watch was. `isZero` starts a new measuring run.
        case manual(offset: Double, isZero: Bool)
        case timegrapher(TimegrapherResult)
    }
    public var id: String
    public var at: Date
    public var source: Source
    public var position: String?
    /// False when the phone had no network time to compare against.
    public var synced: Bool?
    public init(id: String, at: Date, source: Source, position: String? = nil, synced: Bool? = nil) {
        (self.id, self.at, self.source, self.position, self.synced) = (id, at, source, position, synced)
    }
}

public struct ValueEntry: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var day: CalendarDay
    public var value: Double
    public var note: String?
}

public struct PhotoInfo: Codable, Sendable, Equatable {
    public var taken: Date?
    public var latitude: Double?, longitude: Double?
    public var town: String?, region: String?
    public var note: String?
}

public struct Gallery: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var coverPhotoID: String?
    public var photoIDs: [String]
}

public struct Place: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var latitude: Double, longitude: Double
    public var day: CalendarDay?
    public var name: String?
    public var photoIDs: [String]
}

public struct StoredDocument: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var fileID: String
    public var name: String
    public var added: Date?
}

public struct Watch: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var status: WatchStatus = .owned
    public var brand: String?, model: String?, reference: String?, nickname: String?, year: Int?, serial: String?
    public var movement: Movement?, calibre: String?, beatsPerHour: Int?, powerReserveHours: Double?, jewels: Int?
    public var caseSize: Double?, thickness: Double?, lugWidth: Double?
    public var caseMaterial: String?, crystal: String?, dial: String?, strap: String?, waterResistance: String?
    public var features: [String] = [], categories: [String] = []
    public var purchased: CalendarDay?, price: Double?, sellerType: String?, seller: String?, sellerAddress: String?, sellerContact: String?
    public var hasBox = false, hasPapers = false, condition: String?
    public var targetPrice: Double?
    public var sold: CalendarDay?, soldPrice: Double?, soldTo: String?
    public var lastService: CalendarDay?, serviceEveryYears: Double?, warrantyUntil: CalendarDay?
    public var batteryChanged: CalendarDay?, batteryLastsYears: Double?
    public var howAcquired: String?, whyBought: String?, fromWho: String?, occasion: String?, story: String?, notes: String?
    public var inWill: String?, leaveTo: String?, legacyNote: String?
    public var added: Date?, lastWound: Date?
    public var faceID: String?, faceShape: String?
    public var photoIDs: [String] = []
    public var photoInfo: [String: PhotoInfo] = [:]
    public var galleries: [Gallery] = []
    public var places: [Place] = []
    /// Insurance checklist slot ("front", "serial"…) → photo.
    public var insurancePhotos: [String: String] = [:]
    /// Insurer, policy number and so on, as entered.
    public var insurance: [String: String] = [:]
    public var documents: [StoredDocument] = []
    public var readings: [Reading] = []
    public var values: [ValueEntry] = []

    public init(id: String, name: String) { self.id = id; self.name = name }

    /// Every stored picture or file this watch needs.
    public var fileIDs: Set<String> {
        var ids = Set(photoIDs)
        if let faceID { ids.insert(faceID) }
        for g in galleries { ids.formUnion(g.photoIDs) }
        for p in places { ids.formUnion(p.photoIDs) }
        ids.formUnion(insurancePhotos.values)
        ids.formUnion(documents.map(\.fileID))
        return ids
    }
}

/// One stretch on the wrist. `off` is empty while it's still being worn.
public struct Wear: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var watchID: String
    public var on: Date
    public var off: Date?
    public init(id: String, watchID: String, on: Date, off: Date?) { (self.id, self.watchID, self.on, self.off) = (id, watchID, on, off) }
}
