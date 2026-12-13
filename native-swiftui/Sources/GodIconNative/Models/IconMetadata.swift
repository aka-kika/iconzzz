import Foundation

struct IconMetadata: Codable {
    var names: [String: String]
    var sources: [String: String]
    var used: [String: Bool]
    /// Each icon's crop — zoom, position, roundness — relative to its original
    /// in `originals/`. Saving re-renders from the original with these, so a
    /// crop can be reopened and changed. Icons with no entry use the defaults
    /// (no zoom, centred, Apple's macOS 26 icon roundness).
    var crops: [String: CropSettings]
    /// What Apple Intelligence sees in the artwork ("Blue Nested Squares").
    /// Kept for every icon, including hand-named ones, so search can find an
    /// icon by what it looks like.
    var descriptions: [String: String]
    /// Names an icon used to have. Search matches them, so an icon stays
    /// findable by the name a note or another project still uses.
    var aliases: [String: [String]]
    /// Sidebar collections, in sidebar order. Each holds icon ids, so a
    /// rename re-keys them the same way it moves `aliases`.
    var collections: [IconCollection]
    /// Tags by icon id: Apple Intelligence's, hers, and the ones she took off.
    var tags: [String: IconTags] = [:]
    /// The default Round this file's crops were saved against. Files from
    /// before 0.9.0 have none: their crops at the old default (Apple's shape
    /// before macOS 26) move to the new one when the file is read, once.
    var roundDefault: Double = CropSettings.appleRoundness
    /// Keys this build does not know, written back unchanged.
    var extras: [String: JSONValue] = [:]

    static let empty = IconMetadata(
        names: [:],
        sources: [:],
        used: [:],
        crops: [:],
        descriptions: [:],
        aliases: [:],
        collections: []
    )

    private enum CodingKeys: String, CodingKey {
        case names, sources, used, crops, descriptions, aliases, collections, roundDefault, tags
        /// Written by 0.3–0.4.0, which stored only a roundness override. Read,
        /// folded into `crops`, and never written again.
        case legacyRoundness = "roundness"
    }

    // Written by older builds that lacked the newer keys, so every field
    // decodes leniently rather than failing the whole file.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        names = try container.decodeIfPresent([String: String].self, forKey: .names) ?? [:]
        sources = try container.decodeIfPresent([String: String].self, forKey: .sources) ?? [:]
        used = try container.decodeIfPresent([String: Bool].self, forKey: .used) ?? [:]
        crops = try container.decodeIfPresent([String: CropSettings].self, forKey: .crops) ?? [:]
        descriptions = try container.decodeIfPresent([String: String].self, forKey: .descriptions) ?? [:]
        aliases = try container.decodeIfPresent([String: [String]].self, forKey: .aliases) ?? [:]
        collections = try container.decodeIfPresent([IconCollection].self, forKey: .collections) ?? []
        // One entry at a time: a damaged entry is skipped, so it never makes
        // the names, crops and collections unreadable with it.
        let rawTags = (try? container.decodeIfPresent([String: SkippingBad<IconTags>].self, forKey: .tags)) ?? nil
        tags = (rawTags ?? [:]).compactMapValues(\.value)

        let known = Set(["names", "sources", "used", "crops", "descriptions", "aliases", "collections", "roundness", "roundDefault", "tags"])
        let all = try decoder.container(keyedBy: AnyKey.self)
        for key in all.allKeys where !known.contains(key.stringValue) {
            extras[key.stringValue] = try all.decode(JSONValue.self, forKey: key)
        }

        let legacy = try container.decodeIfPresent([String: Double].self, forKey: .legacyRoundness) ?? [:]
        for (id, roundness) in legacy where crops[id] == nil {
            crops[id] = .fresh(roundness: roundness)
        }

        // 0.9.0: the default Round became Apple's macOS 26 shape. A crop that
        // sat at the old default follows the new one; a Round chosen by hand
        // stays. Once only: after this the file says which default it uses, so
        // a crop later set to the macOS 15 stop on purpose keeps it.
        let savedDefault = try container.decodeIfPresent(Double.self, forKey: .roundDefault)
        if savedDefault == nil {
            for (id, crop) in crops where abs(crop.roundness - CropSettings.macOS15Roundness) < 0.0005 {
                var moved = crop
                moved.roundness = CropSettings.appleRoundness
                crops[id] = moved.isDefault ? nil : moved
            }
        }
        roundDefault = CropSettings.appleRoundness
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(names, forKey: .names)
        try container.encode(sources, forKey: .sources)
        try container.encode(used, forKey: .used)
        try container.encode(crops, forKey: .crops)
        try container.encode(descriptions, forKey: .descriptions)
        try container.encode(aliases, forKey: .aliases)
        try container.encode(collections, forKey: .collections)
        try container.encode(roundDefault, forKey: .roundDefault)
        let keptTags = tags.filter { !$0.value.isEmpty }
        if !keptTags.isEmpty { try container.encode(keptTags, forKey: .tags) }
        var other = encoder.container(keyedBy: AnyKey.self)
        for (key, value) in extras {
            try other.encode(value, forKey: AnyKey(key))
        }
    }

    private struct AnyKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(
        names: [String: String],
        sources: [String: String],
        used: [String: Bool],
        crops: [String: CropSettings],
        descriptions: [String: String],
        aliases: [String: [String]],
        collections: [IconCollection]
    ) {
        self.names = names
        self.sources = sources
        self.used = used
        self.crops = crops
        self.descriptions = descriptions
        self.aliases = aliases
        self.collections = collections
    }
}

/// Decodes a value or nothing, so one bad entry in a dictionary does not fail
/// the whole file.
struct SkippingBad<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}
