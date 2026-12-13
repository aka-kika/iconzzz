import Foundation
import NaturalLanguage

/// Search that reads a sentence. "calm minimal icon" or "icon with bunny":
/// filler words drop out, every word is taken in its base form ("bunnies" is
/// bunny), and each one that is left must be found in an icon's name, a former
/// name, a tag, or what Apple Intelligence saw in it. Close words count too, at
/// half weight: a short table of icon words first (bunny = rabbit), then Apple's
/// own word vectors, kept tight and only for words the library already has.
/// Everything runs on the Mac; nothing goes over the network.
@MainActor
final class IconSearch {
    /// One icon, as search sees it.
    struct Document {
        let id: String
        /// The name she sees, lowercased: an exact match wins.
        let name: String
        let fields: [Field]
    }

    struct Field {
        /// How much a match here counts.
        let weight: Double
        /// Base forms of the words.
        let words: Set<String>
        /// The words as written, lowercased, for part-of-word matches ("feath").
        let text: String
    }

    enum Weight {
        static let name = 3.0
        static let formerName = 2.5
        static let ownTag = 2.5
        static let subject = 2.0
        static let description = 1.5
        static let style = 1.2
        static let shape = 1.0
        static let fileWord = 0.75
        /// A close word counts half of what the word itself would.
        static let close = 0.5
        static let exactName = 100.0
    }

    /// Words that say nothing about the picture.
    static let filler: Set<String> = [
        "a", "an", "the", "with", "of", "for", "and", "or", "in", "on", "at", "to", "by",
        "that", "this", "these", "those", "some", "something", "any", "one", "ones",
        "icon", "icons", "app", "apps", "logo", "image", "images",
        "look", "looks", "looking", "like", "show", "shows", "showing", "has", "have", "having",
        "is", "are", "it", "its", "me", "my", "find", "kind", "sort", "very", "really",
        "bit", "little", "please", "which", "what", "where", "maybe", "kinda", "sorta",
        "about", "related", "featuring", "contains", "containing", "depicting", "shown", "showing",
        "kind", "type", "style", "vibe", "feel", "feeling", "mood", "thing", "stuff",
    ]

    /// Icon words that mean the same, both ways.
    static let closeGroups: [[String]] = [
        ["plane", "airplane", "aeroplane", "aircraft", "jet", "airliner", "flight"],
        ["cat", "kitten", "kitty", "feline"],
        ["dog", "puppy", "pup", "canine"],
        ["bunny", "rabbit", "hare"],
        ["money", "cash", "coin", "dollar", "currency", "payment", "pay", "budget", "finance", "bank", "wallet", "price"],
        ["music", "song", "melody", "tune"],
        ["audio", "sound", "podcast", "speaker"],
        ["chat", "message", "messaging", "conversation", "bubble"],
        ["mail", "email", "envelope", "letter", "inbox"],
        ["photo", "photograph", "picture", "camera"],
        ["calm", "serene", "peaceful", "tranquil", "quiet", "soothing", "gentle", "relaxed", "soft"],
        ["minimal", "minimalist", "simple", "clean", "plain", "flat", "sparse"],
        ["vivid", "vibrant", "bright", "colorful", "colourful"],
        ["cute", "adorable", "sweet", "kawaii"],
        ["retro", "vintage", "nostalgic"],
        ["playful", "fun", "whimsical", "cheerful"],
        ["elegant", "refined", "classy", "luxury", "luxurious"],
        ["home", "house"],
        ["settings", "setting", "gear", "cog", "preferences"],
        ["calendar", "date", "schedule"],
        ["heart", "love"],
        ["star", "favorite", "favourite"],
        ["leaf", "plant", "foliage"],
        ["flower", "blossom", "bloom", "floral"],
        ["tree", "forest"],
        ["run", "running", "runner", "jog"],
        ["car", "vehicle", "automobile"],
        ["rocket", "spaceship", "spacecraft"],
        ["lock", "padlock", "security", "secure"],
        ["globe", "world", "earth", "planet"],
        ["phone", "call", "telephone"],
        ["game", "gaming", "controller", "joystick"],
        ["code", "coding", "programming", "terminal"],
        ["chart", "graph", "analytics", "stats", "statistics"],
        ["shopping", "cart", "shop", "store", "bag"],
        ["round", "circle", "circular", "rounded"],
        ["square", "squared", "boxy"],
        ["grey", "gray"],
        ["colour", "color"],
        ["moon", "crescent"],
        ["sun", "sunny", "sunshine"],
        ["book", "reading", "read"],
        ["travel", "trip", "journey", "vacation", "holiday"],
        ["people", "person", "persons"],
        ["file", "document"],
        ["bulb", "lightbulb"],
        ["sport", "workout", "exercise", "gym"],
    ]

    /// Topics: a word for an idea and the things that show it. The topic word
    /// finds its members; a member finds the topic word, never the other
    /// members, so "sun" finds weather icons but not every cloud.
    static let topics: [String: [String]] = [
        "sleep": ["bed", "night", "nap", "rest", "dream", "pillow", "hotel"],
        "weather": ["sun", "cloud", "rain", "snow", "forecast", "umbrella"],
        "art": ["paint", "paintbrush", "brush", "drawing", "sketch", "design", "pencil"],
        "nature": ["plant", "leaf", "tree", "flower", "garden"],
        "team": ["people", "contact", "group", "community", "friend"],
        "task": ["todo", "list", "checklist", "check"],
        "storage": ["file", "folder", "archive", "box"],
        "time": ["clock", "timer", "watch", "hourglass"],
        "idea": ["bulb", "lamp", "light"],
        "navigation": ["map", "location", "direction", "route", "compass", "pin"],
        "fitness": ["run", "running", "sport", "workout", "gym"],
        "food": ["meal", "restaurant", "dining", "dinner", "recipe", "cooking", "kitchen", "fork", "knife"],
        "night": ["moon", "star", "stars"],
    ]

    /// Apple's word vectors: a neighbour counts only this close (0 is the same
    /// word). Looser, and "rabbit" finds squirrels and "night" finds morning.
    static let closeDistance = 0.78

    static let maxQueryLength = 200
    static let maxTerms = 12

    private lazy var tagger = NLTagger(tagSchemes: [.lemma])
    private lazy var embedding = NLEmbedding.wordEmbedding(for: .english)
    private var baseForms: [String: String] = [:]
    private var neighbours: [String: Set<String>] = [:]
    /// A word's synonyms, plus its topic's members when it is a topic word,
    /// plus the topic word when it is a member. Groups never chain.
    private lazy var groupOf: [String: Set<String>] = {
        var map: [String: Set<String>] = [:]
        for group in Self.closeGroups {
            for word in group { map[word, default: []].formUnion(group) }
        }
        for (topic, members) in Self.topics {
            map[topic, default: []].formUnion(members)
            for member in members { map[member, default: []].insert(topic) }
        }
        return map
    }()

    // MARK: Words

    /// A word's base form: "bunnies" is bunny, "flying" is fly.
    func base(_ word: String) -> String {
        if let known = baseForms[word] { return known }
        var result = word
        if word.count > 3, word.allSatisfy(\.isLetter) {
            tagger.string = word
            if let lemma = tagger.tag(at: word.startIndex, unit: .word, scheme: .lemma).0?.rawValue.lowercased(),
               !lemma.isEmpty {
                result = lemma
            }
        }
        baseForms[word] = result
        return result
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// The words a query searches for: filler out, each with its base form.
    /// A query of filler only ("icon") searches for what it says.
    func terms(_ query: String) -> [(raw: String, base: String)] {
        // A pasted page would be hundreds of terms on the main thread: the
        // first 200 letters and 12 words are plenty for a search.
        let all = Array(Self.words(String(query.prefix(Self.maxQueryLength))).prefix(Self.maxTerms))
        let kept = all.filter { !Self.filler.contains($0) }
        return (kept.isEmpty ? all : kept).map { ($0, base($0)) }
    }

    /// Words close to a term that this library has, the term itself left out.
    func closeWords(to term: String, in vocabulary: Set<String>) -> Set<String> {
        var close = groupOf[term] ?? []
        if let cached = neighbours[term] {
            close.formUnion(cached)
        } else {
            var found = Set<String>()
            if let embedding, embedding.contains(term) {
                for (word, distance) in embedding.neighbors(for: term, maximumCount: 20) where distance <= Self.closeDistance {
                    found.insert(base(word.lowercased()))
                }
            }
            neighbours[term] = found
            close.formUnion(found)
        }
        close.remove(term)
        return close.intersection(vocabulary)
    }

    // MARK: Index

    func document(id: String, name: String, formerNames: [String], description: String?,
                  tags: IconTags?, source: String?) -> Document {
        func field(_ weight: Double, _ parts: [String]) -> Field? {
            let text = parts.joined(separator: " ").lowercased()
            let words = Set(Self.words(text).map(base))
            return words.isEmpty ? nil : Field(weight: weight, words: words, text: text)
        }
        let tags = tags ?? IconTags()
        let fields = [
            field(Weight.name, [name, id]),
            field(Weight.formerName, formerNames),
            field(Weight.ownTag, tags.own),
            field(Weight.subject, tags.subject.filter { !tags.removed.contains($0) }),
            field(Weight.description, [description ?? ""]),
            field(Weight.style, tags.style.filter { !tags.removed.contains($0) }),
            field(Weight.shape, tags.shape.filter { !tags.removed.contains($0) }),
            field(Weight.fileWord, tags.fileTags(source: source)),
        ].compactMap { $0 }
        return Document(id: id, name: name.lowercased(), fields: fields)
    }

    // MARK: Ranking

    /// The ids that match, best first; ties keep the order given.
    func rank(_ query: String, documents: [Document]) -> [String] {
        let terms = terms(query)
        guard !terms.isEmpty else {
            // Only signs or an emoji: nothing to look for, so nothing found,
            // rather than every icon looking like a match.
            return query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? documents.map(\.id) : []
        }
        let vocabulary = documents.reduce(into: Set<String>()) { set, doc in
            for field in doc.fields { set.formUnion(field.words) }
        }
        let close = terms.map { closeWords(to: $0.base, in: vocabulary) }
        let wholeQuery = query.lowercased().trimmingCharacters(in: .whitespaces)

        struct Hit { let index: Int; let id: String; let matched: Int; let score: Double }
        var hits: [Hit] = []
        for (index, doc) in documents.enumerated() {
            var matched = 0
            var score = 0.0
            for (i, term) in terms.enumerated() {
                let s = Self.score(term, close: close[i], in: doc)
                if s > 0 { matched += 1; score += s }
            }
            guard matched > 0 else { continue }
            if doc.name == wholeQuery { score += Weight.exactName }
            hits.append(Hit(index: index, id: doc.id, matched: matched, score: score))
        }
        // Every word must be found. When no icon has them all, the icons with
        // the most of them show instead of an empty grid.
        let most = hits.map(\.matched).max() ?? 0
        let needed = most == terms.count ? terms.count : (terms.count >= 2 ? most : terms.count)
        return hits
            .filter { $0.matched >= needed }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }
            .map(\.id)
    }

    private static func score(_ term: (raw: String, base: String), close: Set<String>, in doc: Document) -> Double {
        var best = 0.0
        for field in doc.fields {
            let w = field.weight
            if field.words.contains(term.base) || field.words.contains(term.raw) {
                best = max(best, w)
            } else if field.words.contains(where: { $0.hasPrefix(term.raw) || $0.hasPrefix(term.base) }) {
                best = max(best, 0.8 * w)
            } else if term.raw.count >= 3, field.text.contains(term.raw) {
                best = max(best, 0.6 * w)
            } else if !close.isEmpty, !field.words.isDisjoint(with: close) {
                best = max(best, Weight.close * w)
            }
        }
        return best
    }
}
