import Foundation

/// Any JSON value, read leniently: the web app has saved some numbers as text and some text as numbers over time.
public enum JSONValue: Decodable, Sendable, Equatable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public subscript(_ key: String) -> JSONValue {
        if case .object(let o) = self { return o[key] ?? .null }
        return .null
    }
    public var isEmpty: Bool {
        switch self {
        case .null: return true
        case .string(let s): return s.isEmpty
        case .array(let a): return a.isEmpty
        case .object(let o): return o.isEmpty
        default: return false
        }
    }
    public var text: String? {
        switch self {
        case .string(let s): return s.isEmpty ? nil : s
        case .number(let n): return n.rounded() == n && abs(n) < 1e15 ? String(Int64(n)) : String(n)
        default: return nil
        }
    }
    public var double: Double? {
        switch self {
        case .number(let n): return n
        case .string(let s): return Double(s.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }
    public var int: Int? { double.flatMap { Int(exactly: $0.rounded()) } }
    public var flag: Bool { if case .bool(let b) = self { return b }; return false }
    public var items: [JSONValue] { if case .array(let a) = self { return a }; return [] }
    public var fields: [String: JSONValue] { if case .object(let o) = self { return o }; return [:] }
    /// A moment saved as milliseconds since 1970.
    public var moment: Date? { double.map { Date(timeIntervalSince1970: $0 / 1000) } }
    public var day: CalendarDay? { text.flatMap(CalendarDay.init) }
}
