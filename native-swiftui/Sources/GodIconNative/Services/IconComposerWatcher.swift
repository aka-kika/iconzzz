import CoreServices
import Foundation

/// Watches the `icon-composer/` folder and reports which `.icon` documents
/// changed, so a save in Icon Composer flows straight back into the library.
///
/// FSEvents rather than polling: Icon Composer saves a package atomically, and
/// the writes happen inside it where a directory vnode source would not see them.
final class IconComposerWatcher {
    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "iconzzz.icon-composer-watcher")
    private let rootURL: URL
    private let handler: @Sendable (Set<String>) -> Void

    /// `handler` is called with the base names of the documents that changed —
    /// "Blue Nested Squares" for `Blue Nested Squares.icon`.
    init(rootURL: URL, handler: @escaping @Sendable (Set<String>) -> Void) {
        self.rootURL = rootURL
        self.handler = handler
    }

    deinit {
        // Not MainActor-isolated, so it has to tear down its own stream.
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    func start() {
        guard stream == nil else { return }
        try? FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let info = Unmanaged.passUnretained(self).toOpaque()
        var context = FSEventStreamContext(
            version: 0,
            info: info,
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<IconComposerWatcher>.fromOpaque(info).takeUnretainedValue()
            let pathValues = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            watcher.report(paths: Array(pathValues.prefix(count)))
        }

        guard let stream = FSEventStreamCreate(
            nil,
            callback,
            &context,
            [rootURL.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.4,
            // UseCFTypes is what makes the callback's `paths` a CFArray of
            // CFString. Without it the callback is handed a raw char** and the
            // bridge below reads garbage.
            UInt32(kFSEventStreamCreateFlagFileEvents
                   | kFSEventStreamCreateFlagNoDefer
                   | kFSEventStreamCreateFlagUseCFTypes)
        ) else {
            return
        }

        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    /// The document a changed path belongs to: the last ".icon" folder in it.
    static func documentName(in path: String) -> String? {
        path.split(separator: "/")
            .last { $0.hasSuffix(".icon") }
            .map { String($0.dropLast(".icon".count)) }
    }

    private func report(paths: [String]) {
        var names: Set<String> = []

        // FSEvents reports fully resolved paths (/private/tmp/…) while the
        // library root may be the shortened form (/tmp/…), so matching on a
        // prefix is unreliable. The stream only ever watches icon-composer, and
        // documents are never nested, so the last ".icon" component is the
        // document: a parent folder of the library may end in ".icon" too.
        for path in paths {
            // Finder's .DS_Store and other hidden files are not a save.
            if (path as NSString).lastPathComponent.hasPrefix(".") { continue }
            guard let component = Self.documentName(in: path) else { continue }
            names.insert(component)
        }

        guard !names.isEmpty else { return }
        handler(names)
    }
}
