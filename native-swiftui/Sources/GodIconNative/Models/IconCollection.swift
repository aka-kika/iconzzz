import Foundation

/// A named, ordered set of icons, shown in the sidebar under Collections.
/// It holds icon ids only: an icon can sit in several collections, and
/// deleting a collection never touches an icon.
struct IconCollection: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    /// In the order the collection shows them.
    var iconIDs: [String]

    init(id: String = UUID().uuidString, name: String, iconIDs: [String] = []) {
        self.id = id
        self.name = name
        self.iconIDs = iconIDs
    }

    private enum CodingKeys: String, CodingKey { case id, name, iconIDs }

    /// Lenient, so a hand-edited or newer entry missing a field still loads
    /// instead of making the whole metadata file unreadable.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "Collection"
        iconIDs = (try? container.decodeIfPresent([String].self, forKey: .iconIDs)) ?? []
    }
}

/// Any JSON value, so keys this build does not know (written by a newer
/// build, or by hand) survive a round trip through `icons.meta.json`.
enum JSONValue: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
