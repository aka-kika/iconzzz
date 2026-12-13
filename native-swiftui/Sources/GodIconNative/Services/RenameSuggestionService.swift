import AppKit
import Foundation
import FoundationModels

/// Names an icon from what it actually looks like, using the on-device Apple
/// Intelligence model. Falls back to cleaning up the file name when Apple
/// Intelligence is off, unavailable, or the model declines to answer.
///
/// Everything here runs on-device: no image ever leaves the Mac.
struct RenameSuggestionService {

    // MARK: - Availability

    enum Availability: Equatable {
        case ready
        /// Apple Intelligence is present but cannot be used right now.
        case unavailable(String)
        /// This Mac or this OS has no vision-capable on-device model.
        case unsupported

        var isReady: Bool { self == .ready }

        /// False on a Mac that can never run it. Its buttons are then hidden,
        /// not greyed, as Apple does with its own Apple Intelligence features;
        /// Settings and About still say why (coordinator, 2026-12-12).
        var isPossible: Bool { self != .unsupported }

        /// A short line for the UI. `nil` when everything is fine.
        var explanation: String? {
            switch self {
            case .ready: nil
            case .unavailable(let reason): reason
            case .unsupported: "This Mac has no on-device image model."
            }
        }
    }

    /// The answer, kept for a few seconds. Asking the system reads its
    /// eligibility files and talks to a service each time (several ms), and
    /// 0.9.0 asked once per visible grid tile on every redraw: a third of the
    /// main thread while a crop slider moved. Kept for 10 s, and asked again
    /// at once when the app comes to the front (Settings may have changed).
    static var availability: Availability {
        AvailabilityCache.shared.value(ask: askSystem)
    }

    private static func askSystem() -> Availability {
        guard #available(macOS 27.0, *) else { return .unsupported }
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            guard model.capabilities.contains(.vision) else { return .unsupported }
            return .ready
        case .unavailable(.appleIntelligenceNotEnabled):
            return .unavailable("Turn Apple Intelligence on in System Settings.")
        case .unavailable(.modelNotReady):
            return .unavailable("Apple Intelligence is still downloading its model.")
        case .unavailable(.deviceNotEligible):
            return .unsupported
        case .unavailable:
            return .unavailable("Apple Intelligence is unavailable right now.")
        }
    }

    // MARK: - Naming

    /// Looks at the image and returns a short descriptive name, or `nil` when
    /// the on-device model could not produce one. Callers fall back to
    /// `suggestedName(forFileName:)`.
    func suggestedName(forImageAt url: URL) async -> String? {
        guard #available(macOS 27.0, *), Self.availability.isReady else { return nil }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }

        // A fresh session per icon: no transcript carried between images, so one
        // icon's description can never colour the next one's.
        let session = LanguageModelSession(instructions: Self.instructions)

        do {
            let response = try await session.respond(
                generating: IconNaming.self,
                options: GenerationOptions(temperature: 0.2)
            ) {
                "Name this app icon."
                Attachment(imageURL: url)
            }
            return Self.tidy(response.content.name)
        } catch {
            return nil
        }
    }

    /// Tags for an image: what it shows, its style or mood, its shape. `nil`
    /// when the on-device model could not answer.
    func suggestedTags(forImageAt url: URL) async -> (subject: [String], style: [String], shape: [String])? {
        guard #available(macOS 27.0, *), Self.availability.isReady else { return nil }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        // A fresh session per icon, as for names.
        let session = LanguageModelSession(instructions: Self.taggingInstructions)
        do {
            let response = try await session.respond(
                generating: IconTagging.self,
                options: GenerationOptions(temperature: 0.2)
            ) {
                "Tag this app icon."
                Attachment(imageURL: url)
            }
            let tags = response.content
            // Parts and plain shapes ("line", "dot", "handle") say nothing a
            // search would ask for; numbers and colours neither.
            let subject = tags.subject.filter { !Self.vagueSubjects.contains($0.lowercased()) }
            return (subject, tags.style, tags.shape)
        } catch {
            return nil
        }
    }

    /// Subject words that name a part, a plain shape, a colour or a count.
    static let vagueSubjects: Set<String> = [
        "line", "lines", "shape", "shapes", "dot", "dots", "circle", "circles", "square", "squares",
        "rectangle", "rectangles", "grid", "bar", "bars", "base", "handle", "tip", "shade", "sign",
        "symbol", "object", "color", "colour", "colors", "colours", "background", "one", "two", "three",
        "green", "blue", "red", "yellow", "white", "black", "pink", "purple", "orange", "brown", "grey", "gray",
    ]

    @available(macOS 27.0, *)
    private static let taggingInstructions = """
    You tag app icon artwork so a designer can find it by searching in plain words.
    Use lowercase English words. Only what is actually visible.
    Subjects are the things a person would search for: the object, animal, plant or \
    activity the icon shows, and a word for its idea only when the picture clearly \
    means it. Never parts of a thing or plain shapes (line, dot, circle, handle), \
    never colours, never counts.
    Never brand names, never the words icon, app, logo or image.
    """

    @available(macOS 27.0, *)
    private static let instructions = """
    You name app icon artwork for a designer's searchable library.
    Describe only what is actually visible in the image.
    Never invent brand names, never repeat a word, never use the words Icon or App.
    """

    /// Trims the model's answer down to a clean file-safe name.
    private static func tidy(_ raw: String) -> String? {
        let words = raw
            .replacingOccurrences(of: #"[^A-Za-z0-9 ]"#, with: " ", options: .regularExpression)
            .split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty }

        // Drop the filler the model sometimes leads with.
        let filler: Set<String> = ["icon", "app", "the", "a", "an", "image", "logo"]
        var seen: Set<String> = []
        let kept = words
            .filter { !filler.contains($0.lowercased()) }
            .filter { seen.insert($0.lowercased()).inserted }
            .prefix(4)
            .map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }

        let name = kept.joined(separator: " ")
        return name.isEmpty ? nil : name
    }

    // MARK: - Which names are worth keeping

    /// True when a name carries nothing a person chose: camera-roll and
    /// generator exports ("Img 1044", "ChatGPT Image May 12, 2026 …"),
    /// Midjourney job names ("019 mj app vector var3 4d71db"), size-stamped
    /// exports ("macos icon glass v3 1024x1024 v08").
    ///
    /// Anything that survives stripping those patterns is treated as chosen —
    /// "Vera Option 1", "appAudit Minimal Option 5", "mac os icon . github icon
    /// sitting on a shelf" all name the project an icon was made for, and an
    /// AI description of the artwork would throw that away.
    ///
    /// A name needs a generator's mark as well (an export prefix, a hash, a
    /// size or date stamp, a version tag): "UI", "Go", "Minimal" or
    /// "Option 2" carry none, so they were typed by someone and stay.
    static func isMachineGenerated(_ name: String) -> Bool {
        let lowered = name.lowercased().trimmingCharacters(in: .whitespaces)

        // Export sources that never carry a chosen name, whatever follows.
        if lowered.range(of: #"^u\d{6,}"#, options: .regularExpression) != nil { return true }   // Midjourney user id
        if lowered.range(of: #"^\d{2,3} mj\b"#, options: .regularExpression) != nil { return true }

        let tokens = lowered
            .components(separatedBy: CharacterSet(charactersIn: " _-.,()@—"))
            .filter { !$0.isEmpty }

        // A word someone chose: letters only, two or more, not filler.
        let meaningful = tokens.filter { token in
            !noiseWords.contains(token)
                && token.count >= 2
                && token.allSatisfy(\.isLetter)
        }
        guard meaningful.isEmpty else { return false }

        return tokens.contains { token in
            generatorWords.contains(token)
                || token.range(of: #"^\d+x\d+$"#, options: .regularExpression) != nil            // 1024x1024
                || token.range(of: #"^\d{4,}$"#, options: .regularExpression) != nil              // 2026, 0787, job ids
                || token.range(of: #"^(?=.*\d)[0-9a-f]{6,}$"#, options: .regularExpression) != nil // hashes
                || (token.rangeOfCharacter(from: .decimalDigits) != nil
                    && token.rangeOfCharacter(from: .letters) != nil)                            // v02, var3, glass2
        }
    }

    /// Words only an exporter or a generator writes into a file name.
    private static let generatorWords: Set<String> = [
        "img", "image", "images", "chatgpt", "gemini", "generated", "midjourney", "mj", "httpss", "run",
        "matrix", "media", "asset", "assets", "screenshot", "untitled", "download"
    ]

    /// Words that appear in generated names without saying anything about the
    /// icon: export prefixes, platform words, prompt filler, style tags, dates.
    private static let noiseWords: Set<String> = [
        "img", "image", "images", "chatgpt", "gemini", "generated", "midjourney", "mj", "httpss", "run",
        "matrix", "media", "asset", "assets", "screenshot", "untitled", "download", "copy", "test",
        "icon", "icons", "app", "apps", "appicon", "mac", "macos", "os", "ios", "ipad", "iphone",
        "dark", "light", "default", "tinted", "clear", "var", "version", "final", "new", "re",
        "redesign", "design", "option", "alt", "draft", "luxury", "vector", "glass", "minimal",
        "minimalist", "flat", "gradient", "transparent", "cutout", "refined", "layered", "simple",
        "modern", "style", "styled", "shiny", "glossy", "the", "of", "for", "with", "this", "is",
        "on", "in", "to", "and", "following", "hig", "at", "by", "jan", "feb", "mar", "apr", "may",
        "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec", "am", "pm", "background", "removed",
        "framed", "make", "variation", "variations", "more", "high", "end", "texture", "name",
        "followin", "guidline", "guideline", "profile"
    ]

    // MARK: - Fallback

    func suggestedName(forFileName fileName: String) -> String {
        let cleaned = cleanName(from: fileName)
        return cleaned.isEmpty ? "Icon" : cleaned
    }

    private func cleanName(from value: String) -> String {
        let base = (value as NSString).deletingPathExtension
        let withoutUUIDs = base.replacingOccurrences(
            of: #"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"#,
            with: " ",
            options: [.regularExpression, .caseInsensitive]
        )
        let cleaned = withoutUUIDs
            .replacingOccurrences(of: #"https?s?\.mj\.run[A-Za-z0-9-]*"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"[_-]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\b(icon|mac|os|app|name|sref|chaos|seed)\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return cleaned
            .split(separator: " ")
            .prefix(5)
            .map { word in
                word.prefix(1).uppercased() + word.dropFirst().lowercased()
            }
            .joined(separator: " ")
    }
}

@available(macOS 27.0, *)
@Generable
private struct IconTagging {
    @Guide(description: "What the artwork shows and its idea, as words a person would search for: the main subject first, then its idea. Examples: a rabbit icon gives 'rabbit'; a camera gives 'camera', 'photo'. Not parts, shapes, colours or counts.", .count(1...4))
    var subject: [String]
    @Guide(description: "Its mood first, then its style, as single words. Mood examples: 'calm', 'playful', 'cheerful', 'serious', 'warm', 'cute'. Style examples: 'minimal', 'bold', 'retro', 'elegant', 'flat'.", .count(1...3))
    var style: [String]
    @Guide(description: "The subject's shape, as single words, if it has a clear one. Examples: 'round', 'square', 'tall', 'wide'.", .count(0...2))
    var shape: [String]
}

@available(macOS 27.0, *)
@Generable
private struct IconNaming {
    @Guide(description: """
    A two to four word Title Case name for this icon. Lead with the dominant \
    colour or material, then the main shape or subject. Examples: \
    'Blue Nested Squares', 'Amber Sunrise Arch', 'Charcoal Glass Diamond'. \
    No punctuation, no brand names, no file names, no word 'Icon'.
    """)
    var name: String
}

/// Holds the last Apple Intelligence answer (see `availability`). Locked, as
/// naming runs ask from background tasks too.
private final class AvailabilityCache: @unchecked Sendable {
    static let shared = AvailabilityCache()
    private static let lifetime: TimeInterval = 10
    private let lock = NSLock()
    private var answer: (value: RenameSuggestionService.Availability, at: Date)?
    private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: nil
        ) { [weak self] _ in self?.forget() }
    }

    func value(ask: () -> RenameSuggestionService.Availability) -> RenameSuggestionService.Availability {
        lock.lock()
        if let answer, Date().timeIntervalSince(answer.at) < Self.lifetime {
            lock.unlock()
            return answer.value
        }
        lock.unlock()
        let fresh = ask()
        lock.lock()
        answer = (fresh, Date())
        lock.unlock()
        return fresh
    }

    func forget() {
        lock.lock()
        answer = nil
        lock.unlock()
    }
}
