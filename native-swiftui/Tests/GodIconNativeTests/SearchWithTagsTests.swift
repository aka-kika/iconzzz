import Foundation
import Testing
@testable import GodIconNative

/// Search with tags (0.9.0): a sentence in, ranked icons out, on the Mac.
@MainActor
struct SearchWithTagsTests {
    let search = IconSearch()

    /// A small made-up library. No Apple Intelligence needed: AI tags here are
    /// written the way a run would write them.
    func library() -> [IconSearch.Document] {
        [
            search.document(id: "Atlas Travel", name: "Atlas Travel", formerNames: [], description: "White Airplane On Blue",
                            tags: IconTags(subject: ["airplane"], style: ["minimal", "calm"], shape: ["rounded"]), source: "plane-final-1024.png"),
            search.document(id: "Hop Notes", name: "Hop Notes", formerNames: [], description: nil,
                            tags: IconTags(own: ["rabbit", "notes"]), source: nil),
            search.document(id: "Garden Bell", name: "Garden Bell", formerNames: ["Tulip"], description: "Pink Tulip Flower",
                            tags: IconTags(subject: ["tulip", "flower"], style: ["playful", "bright"]), source: nil),
            search.document(id: "Quiet Hours", name: "Quiet Hours", formerNames: [], description: "Moon And Stars",
                            tags: IconTags(subject: ["moon"], style: ["serene", "simple"]), source: nil),
            search.document(id: "Plane", name: "Plane", formerNames: [], description: "Paper Plane",
                            tags: IconTags(subject: ["paper plane"]), source: nil),
        ]
    }

    @Test func fillerWordsDropOut() {
        #expect(search.terms("icon with bunny").map(\.base) == ["bunny"])
        #expect(search.terms("calm minimal icon").map(\.base) == ["calm", "minimal"])
        // Only filler: search for what it says rather than everything.
        #expect(search.terms("icon").map(\.raw) == ["icon"])
    }

    @Test func iconWithBunnyFindsTheRabbitTaggedByHand() {
        let ids = search.rank("icon with bunny", documents: library())
        #expect(ids.first == "Hop Notes")
    }

    @Test func calmMinimalIconFindsTheCalmMinimalOnesFirst() {
        let ids = search.rank("calm minimal icon", documents: library())
        #expect(ids.first == "Atlas Travel") // calm + minimal, both exact
        #expect(ids.contains("Quiet Hours")) // serene + simple: close words
        #expect(!ids.contains("Garden Bell"))
    }

    @Test func closeWordsFromARealRun() {
        // Tags as Tag Library wrote them on a test Mac (Apple M1, macOS 27.2).
        let docs = [
            search.document(id: "Pocket Budget", name: "Pocket Budget", formerNames: [], description: "A card on mint green",
                            tags: IconTags(subject: ["card", "payment"], style: ["minimal", "bold"], shape: ["rectangular"]), source: nil),
            search.document(id: "Drift Sleep", name: "Drift Sleep", formerNames: [], description: "A bed on lavender",
                            tags: IconTags(subject: ["bed", "sleep"], style: ["minimal", "flat"]), source: nil),
            search.document(id: "Moon Timer", name: "Moon Timer", formerNames: [], description: "A golden moon and stars",
                            tags: IconTags(subject: ["moon", "night"], style: ["calm", "flat"]), source: nil),
        ]
        #expect(search.rank("something with money", documents: docs) == ["Pocket Budget"])
        let sleep = search.rank("icon about sleep", documents: docs)
        #expect(sleep.first == "Drift Sleep")
        #expect(sleep.contains("Moon Timer")) // night, a close word
    }

    @Test func anExactNameWins() {
        let ids = search.rank("plane", documents: library())
        #expect(ids.first == "Plane")
        #expect(ids.contains("Atlas Travel")) // airplane, a close word
    }

    @Test func pluralsAndFormerNamesMatch() {
        #expect(search.rank("tulips", documents: library()).first == "Garden Bell")
        #expect(search.rank("flowers", documents: library()).first == "Garden Bell")
    }

    @Test func partOfAWordStillFinds() {
        #expect(search.rank("garde", documents: library()) == ["Garden Bell"])
    }

    @Test func fileNameWordsAreQuietTagsWithoutTheNoise() {
        #expect(IconTags.fileWords("plane-final-1024.png") == ["plane"])
        #expect(IconTags.fileWords("Logo_copy v2 @2x export untitled.png") == ["logo"])
        #expect(IconTags.fileWords("046 mj app d25719.png") == [])
    }

    @Test func aTagSheRemovedNeverComesBack() {
        var tags = IconTags()
        tags.setAI(subject: ["rabbit", "carrot"], style: ["cute"], shape: [])
        tags.remove("carrot")
        tags.setAI(subject: ["rabbit", "carrot"], style: ["cute"], shape: [])
        #expect(tags.aiTags == ["rabbit", "cute"])
        tags.add("Carrot ")
        #expect(tags.own == ["carrot"])
        #expect(!tags.removed.contains("carrot"))
    }

    @Test func aRunNeverTouchesHerTags() {
        var tags = IconTags(own: ["client", "rabbit"])
        tags.setAI(subject: ["rabbit"], style: [], shape: [])
        #expect(tags.own == ["client", "rabbit"])
        #expect(tags.aiTags.isEmpty) // rabbit shows once, as hers
        #expect(tags.looked)
    }

    @Test func tagsRoundTripThroughTheLibraryFile() throws {
        var metadata = IconMetadata.empty
        metadata.tags["Hop Notes"] = IconTags(subject: ["rabbit"], own: ["notes"], removed: ["carrot"], looked: true)
        metadata.tags["Empty"] = IconTags()
        let data = try JSONEncoder().encode(metadata)
        let json = String(decoding: data, as: UTF8.self)
        #expect(!json.contains("Empty")) // nothing to keep, nothing written
        let again = try JSONDecoder().decode(IconMetadata.self, from: data)
        #expect(again.tags["Hop Notes"] == metadata.tags["Hop Notes"])
        #expect(again.extras["tags"] == nil)
    }

    @Test func aSentenceOnSevenHundredIconsIsInstant() {
        let words = ["red", "blue", "bird", "cloud", "star", "leaf", "note", "cup", "key", "map"]
        let docs = (0..<700).map { i in
            search.document(id: "Icon \(i)", name: "\(words[i % 10].capitalized) \(words[(i / 10) % 10].capitalized) \(i)",
                            formerNames: [], description: "A \(words[(i / 7) % 10]) and a \(words[(i / 3) % 10])",
                            tags: IconTags(subject: [words[i % 10]], style: ["calm"], own: ["client"]), source: "file-\(words[(i + 3) % 10]).png")
        }
        _ = search.rank("warm up", documents: docs)
        let start = Date()
        for query in ["blue bird", "icon with a star", "calm minimal icon", "cloud", "client map"] {
            _ = search.rank(query, documents: docs)
        }
        #expect(Date().timeIntervalSince(start) < 0.25) // five searches, all 700 icons
    }
}
