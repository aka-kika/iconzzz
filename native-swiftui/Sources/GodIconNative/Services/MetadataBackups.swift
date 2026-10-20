import Foundation

/// Copies of `icons.meta.json` taken before it is overwritten.
///
/// Two kinds, kept apart so one cannot crowd out the other:
/// - **Rolling** snapshots before ordinary writes, at most one a minute, newest 40 kept.
/// - **Checkpoints** before a rename, a trash or a bulk operation, labelled with
///   what was about to happen, newest 30 kept. A 500-icon run cannot push the
///   "before" copy out, because it writes rolling snapshots, not checkpoints.
struct MetadataBackups {
    let directory: URL
    let metadataURL: URL

    private static let rollingLimit = 40
    private static let checkpointLimit = 30
    private static let rollingInterval: TimeInterval = 60

    init(rootURL: URL, metadataURL: URL) {
        directory = rootURL
            .appendingPathComponent("backups", isDirectory: true)
            .appendingPathComponent("metadata", isDirectory: true)
        self.metadataURL = metadataURL
    }

    /// Before an ordinary write. Skipped when the last one is under a minute old.
    func snapshot() {
        if let newest = files(checkpoints: false).first,
           let date = modificationDate(of: newest),
           Date().timeIntervalSince(date) < Self.rollingInterval {
            return
        }
        copy(label: nil)
        prune(checkpoints: false, keep: Self.rollingLimit)
    }

    /// Before something worth being able to walk back from. Never skipped.
    /// Throws when the copy could not be made, so the action stops instead
    /// of going ahead without its safety copy. Nil when there is no file yet.
    @discardableResult
    func checkpoint(_ label: String) throws -> URL? {
        guard FileManager.default.fileExists(atPath: metadataURL.path) else { return nil }
        guard let url = copy(label: label) else { throw BackupError.copyFailed(directory.path) }
        prune(checkpoints: true, keep: Self.checkpointLimit)
        return url
    }

    enum BackupError: LocalizedError {
        case copyFailed(String)
        var errorDescription: String? {
            switch self {
            case .copyFailed(let path):
                "No safety copy of icons.meta.json could be made in \(path), so nothing was changed."
            }
        }
    }

    // MARK: - Restoring

    /// The newest copy, of either kind, that still reads as library metadata.
    func newestReadable() -> (url: URL, date: Date)? {
        let all = (files(checkpoints: false) + files(checkpoints: true))
            .compactMap { url in modificationDate(of: url).map { (url: url, date: $0) } }
            .sorted { $0.date > $1.date }
        return all.first { entry in
            (try? JSONDecoder().decode(IconMetadata.self, from: Data(contentsOf: entry.url))) != nil
        }
    }

    /// Puts `backup` in place of icons.meta.json. A file still there (the
    /// damaged one) is kept beside the backups as
    /// `damaged.icons.meta.<stamp>.json`, never deleted, and is not counted
    /// as a backup.
    func restore(_ backup: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        var setAside: URL?
        if fm.fileExists(atPath: metadataURL.path) {
            let kept = directory.appendingPathComponent("damaged.icons.meta.\(Self.stampFormatter.string(from: Date())).json")
            try fm.moveItem(at: metadataURL, to: kept)
            setAside = kept
        }
        do {
            try fm.copyItem(at: backup, to: metadataURL)
        } catch {
            if let setAside { try? fm.moveItem(at: setAside, to: metadataURL) }
            throw error
        }
    }

    // MARK: - Files

    @discardableResult
    private func copy(label: String?) -> URL? {
        guard FileManager.default.fileExists(atPath: metadataURL.path) else { return nil }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let stamp = Self.stampFormatter.string(from: Date())
        let name = label.map { "icons.meta.\(stamp).\(Self.slug($0)).json" } ?? "icons.meta.\(stamp).json"
        let destination = directory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: destination)
        do {
            try FileManager.default.copyItem(at: metadataURL, to: destination)
            // copyItem keeps the source's date; stamp the copy with when it was
            // made, which is what the once-a-minute throttle compares against.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: destination.path)
            return destination
        } catch {
            return nil
        }
    }

    /// Newest first. A checkpoint has a label between the stamp and ".json".
    private func files(checkpoints: Bool) -> [URL] {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        return contents
            .filter { $0.pathExtension == "json" && $0.lastPathComponent.hasPrefix("icons.meta.") }
            .filter { isCheckpoint($0) == checkpoints }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func isCheckpoint(_ url: URL) -> Bool {
        // icons.meta.<stamp>.json has 3 dots; a labelled one has 4.
        url.lastPathComponent.filter { $0 == "." }.count > 3
    }

    private func prune(checkpoints: Bool, keep: Int) {
        for url in files(checkpoints: checkpoints).dropFirst(keep) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func modificationDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    private static func slug(_ label: String) -> String {
        label.lowercased()
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH-mm-ss"
        return formatter
    }()
}
