import Foundation

/// What the sidebar has selected: one of the library's three views, or a
/// collection (by id).
enum LibraryFilter: Hashable {
    case all
    case active
    case used
    case collection(String)

    var collectionID: String? {
        if case .collection(let id) = self { return id }
        return nil
    }

    /// How the sidebar row is remembered between launches.
    var storageValue: String {
        switch self {
        case .all: "all"
        case .active: "active"
        case .used: "used"
        case .collection(let id): "collection:" + id
        }
    }

    init?(storageValue: String?) {
        switch storageValue {
        case "all": self = .all
        case "active": self = .active
        case "used": self = .used
        case let value? where value.hasPrefix("collection:"):
            self = .collection(String(value.dropFirst("collection:".count)))
        default: return nil
        }
    }
}
