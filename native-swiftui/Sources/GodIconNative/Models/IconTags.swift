import Foundation

/// An icon's tags, as `icons.meta.json` keeps them under "tags".
///
/// Two kinds: what Apple Intelligence saw (subject, style or mood, shape),
/// written only by a tagging run, and her own, which a run never touches. A tag
/// she takes off goes into `removed`, so no later run brings it back.
struct IconTags: Codable, Equatable, Sendable {
    /// What the artwork shows: "rabbit", "carrot".
    var subject: [String] = []
    /// Its style or mood: "calm", "minimal", "playful".
    var style: [String] = []
    /// Its shape: "round", "tall".
    var shape: [String] = []
    /// Her own tags.
    var own: [String] = []
    /// Tags she took off, from any source.
    var removed: [String] = []
    /// A tagging run looked at this icon, even if it found nothing to add, so
    /// "untagged icons only" skips it next time.
    var looked = false

    init(subject: [String] = [], style: [String] = [], shape: [String] = [],
         own: [String] = [], removed: [String] = [], looked: Bool = false) {
        self.subject = subject
        self.style = style
        self.shape = shape
        self.own = own
        self.removed = removed
        self.looked = looked
    }

    private enum CodingKeys: String, CodingKey { case subject, style, shape, own, removed, looked }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        subject = try c.decodeIfPresent([String].self, forKey: .subject) ?? []
        style = try c.decodeIfPresent([String].self, forKey: .style) ?? []
        shape = try c.decodeIfPresent([String].self, forKey: .shape) ?? []
        own = try c.decodeIfPresent([String].self, forKey: .own) ?? []
        removed = try c.decodeIfPresent([String].self, forKey: .removed) ?? []
        looked = try c.decodeIfPresent(Bool.self, forKey: .looked) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if !subject.isEmpty { try c.encode(subject, forKey: .subject) }
        if !style.isEmpty { try c.encode(style, forKey: .style) }
        if !shape.isEmpty { try c.encode(shape, forKey: .shape) }
        if !own.isEmpty { try c.encode(own, forKey: .own) }
        if !removed.isEmpty { try c.encode(removed, forKey: .removed) }
        if looked { try c.encode(looked, forKey: .looked) }
    }

    var isEmpty: Bool {
        subject.isEmpty && style.isEmpty && shape.isEmpty && own.isEmpty && removed.isEmpty && !looked
    }

    /// The tags Apple Intelligence gave that are still on, hers left out.
    var aiTags: [String] {
        Self.unique((subject + style + shape).filter { !removed.contains($0) && !own.contains($0) })
    }

    /// Words from the imported file's name that are still on: quiet tags that
    /// need no Apple Intelligence.
    func fileTags(source: String?) -> [String] {
        Self.fileWords(source).filter { !removed.contains($0) && !own.contains($0) && !aiTags.contains($0) }
    }

    /// Adds one of her tags; taking it back off `removed` if it was there.
    mutating func add(_ raw: String) {
        let tag = Self.clean(raw)
        guard !tag.isEmpty else { return }
        removed.removeAll { $0 == tag }
        if !own.contains(tag) { own.append(tag) }
    }

    /// Takes a tag off. Hers simply go; one from a run or the file name is
    /// remembered as removed, so it does not come back.
    mutating func remove(_ raw: String) {
        let tag = Self.clean(raw)
        own.removeAll { $0 == tag }
        if !removed.contains(tag) { removed.append(tag) }
    }

    /// A run's result: the AI tags are replaced; hers and the removed list
    /// stay, and anything she removed is left out.
    /// This entry with the run-written part (subject, style, shape, looked)
    /// put back as it was in `old`; her own tags and removals stay as now.
    func restoringAI(from old: IconTags?) -> IconTags {
        var copy = self
        copy.subject = old?.subject ?? []
        copy.style = old?.style ?? []
        copy.shape = old?.shape ?? []
        copy.looked = old?.looked ?? false
        return copy
    }

    mutating func setAI(subject: [String], style: [String], shape: [String]) {
        let off = removed
        let keep = { (tags: [String]) in Self.unique(tags.map(Self.clean).filter { !$0.isEmpty && !off.contains($0) }) }
        self.subject = keep(subject)
        self.style = keep(style)
        self.shape = keep(shape)
        looked = true
    }

    /// Lowercased, single spaces, no stray punctuation at the ends.
    static func clean(_ raw: String) -> String {
        raw.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
    }

    /// Words in a file name that say something: no extension, no numbers or
    /// sizes, no "final", "copy", "v2" and the like.
    static func fileWords(_ source: String?) -> [String] {
        guard let source, !source.isEmpty else { return [] }
        let stem = (source as NSString).deletingPathExtension
        let words = stem.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
        return unique(words.filter { word in
            word.count >= 3
                && !word.contains(where: \.isNumber) // 1024, @2x, v2, d25719
                && !fileNoise.contains(word)
        })
    }

    /// File-name words that are never about the picture.
    static let fileNoise: Set<String> = [
        "final", "copy", "export", "exported", "untitled", "new", "old", "edit", "edited",
        "draft", "version", "img", "image", "icon", "icons", "appicon", "app", "png", "jpg",
        "jpeg", "heic", "webp", "tiff", "svg", "screenshot", "screen", "shot", "unnamed",
        "file", "the", "and", "for", "with",
    ]

    static func unique(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        return tags.filter { seen.insert($0).inserted }
    }
}
