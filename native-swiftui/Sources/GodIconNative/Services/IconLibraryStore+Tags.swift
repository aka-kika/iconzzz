import Foundation

/// Her tags: added in the inspector or to a whole selection, taken off with a
/// click. Saved straight to icons.meta.json (no files move, so no reload), with
/// one Undo like every other change.
extension IconLibraryStore {
    func tags(for id: String) -> IconTags {
        metadata.tags[id] ?? IconTags()
    }

    /// Every tag in the library, hers first, for suggestions while typing.
    var allTags: [String] {
        var own = Set<String>(), ai = Set<String>()
        for tags in metadata.tags.values {
            own.formUnion(tags.own)
            ai.formUnion(tags.aiTags)
        }
        return own.sorted() + ai.subtracting(own).sorted()
    }

    /// Adds one tag (or several, comma-separated) to these icons.
    func addTag(_ text: String, to ids: [String]) {
        let tags = text.split(separator: ",").map { IconTags.clean(String($0)) }.filter { !$0.isEmpty }
        guard !tags.isEmpty, !ids.isEmpty else { return }
        changeTags(of: ids) { entry in
            for tag in tags { entry.add(tag) }
        }
        let what = tags.count == 1 ? "“\(tags[0])”" : "\(tags.count) tags"
        statusText = ids.count == 1 ? "Tagged \(what)" : "Tagged \(ids.count) icons \(what)"
    }

    /// Takes a tag off. One from Apple Intelligence or the file name stays
    /// off: no later run brings it back.
    func removeTag(_ tag: String, from ids: [String]) {
        guard !ids.isEmpty else { return }
        changeTags(of: ids) { $0.remove(tag) }
        statusText = "Removed “\(tag)”"
    }

    private func changeTags(of ids: [String], _ change: (inout IconTags) -> Void) {
        let previous = Dictionary(uniqueKeysWithValues: ids.map { ($0, metadata.tags[$0]) })
        for id in ids {
            var entry = metadata.tags[id] ?? IconTags()
            change(&entry)
            metadata.tags[id] = entry.isEmpty ? nil : entry
        }
        do {
            try saveMetadata(metadata)
        } catch {
            for (id, value) in previous { metadata.tags[id] = value }
            statusText = "Tags not saved: \(error.localizedDescription)"
            return
        }
        registerUndo { [weak self] in
            guard let self else { return false }
            for (id, value) in previous { self.metadata.tags[id] = value }
            do {
                try self.saveMetadata(self.metadata)
                return true
            } catch {
                self.statusText = "Can't undo: \(error.localizedDescription)"
                return false
            }
        }
    }
}

// MARK: - Tag Library with Apple Intelligence

extension IconLibraryStore {
    var isTaggingLibrary: Bool { libraryTaggingTask != nil }

    /// Icons no run has looked at yet: the ones a run tags.
    var untaggedCount: Int {
        items.filter { !(metadata.tags[$0.id]?.looked ?? false) }.count
    }

    /// Tags every icon no run has looked at: subject, style or mood, shape.
    /// Her tags and the ones she removed are never touched. Stoppable; a
    /// second run carries on with the icons still untagged.
    func startLibraryTagging() {
        guard libraryTaggingTask == nil, libraryNamingTask == nil else { return }
        if let reason = RenameSuggestionService.availability.explanation {
            statusText = "Tag Library needs Apple Intelligence. \(reason)"
            return
        }
        guard untaggedCount > 0 else {
            statusText = "Every icon is tagged"
            return
        }
        do {
            try backups.checkpoint("before library tagging")
        } catch {
            statusText = "Tag Library stopped: \(error.localizedDescription)"
            return
        }
        clearUndo()
        libraryTaggingTask = Task { [weak self] in
            await self?.runLibraryTagging()
            self?.libraryTaggingTask = nil
            self?.libraryTagging = nil
        }
    }

    /// Measured on an Apple M1 (2026-12-12): 24 icons in 120 s.
    static let taggingSecondsPerIcon = 5.0

    /// "About 58 min" for 700 icons; hours past 90 minutes.
    static func taggingEstimate(for count: Int) -> String {
        let minutes = max(1, Int((Double(count) * taggingSecondsPerIcon / 60).rounded()))
        if minutes < 90 { return "About \(minutes) min" }
        let hours = (Double(minutes) / 60 * 2).rounded() / 2
        return "About \(hours.formatted(.number.precision(.fractionLength(0...1)))) hours"
    }

    /// Whether Tag Library can start now; when not, starting it says why.
    var canAskToTagLibrary: Bool {
        RenameSuggestionService.availability.explanation == nil && untaggedCount > 0 && libraryNamingTask == nil
    }

    func stopLibraryTagging() {
        libraryTaggingTask?.cancel()
        statusText = "Stopping..."
    }

    private func runLibraryTagging() async {
        let service = RenameSuggestionService()
        let queue = items.map(\.id).filter { !(metadata.tags[$0]?.looked ?? false) }
        let undoMark = undoGeneration
        var before: [String: IconTags?] = [:]
        var tagged = 0
        var failed = 0
        var saveFailure: String?
        libraryTagging = LibraryNamingProgress(done: 0, total: queue.count, renamed: 0)

        for (index, id) in queue.enumerated() {
            if Task.isCancelled { break }
            // An icon trashed or renamed since the run started is skipped.
            let imageURL = collectionURL.appendingPathComponent("\(id)_1024.png")
            if FileManager.default.fileExists(atPath: imageURL.path) {
                if let result = await service.suggestedTags(forImageAt: imageURL) {
                    // The answer takes seconds: the icon may have been renamed
                    // or trashed meanwhile. Its tags then moved with it (or
                    // left with it), so nothing is written under the old name.
                    if isLive(id) {
                        if before[id] == nil { before[id] = .some(metadata.tags[id]) }
                        // Read again after the wait: she may have tagged it meanwhile.
                        var entry = metadata.tags[id] ?? IconTags()
                        entry.setAI(subject: result.subject, style: result.style, shape: result.shape)
                        metadata.tags[id] = entry
                        tagged += 1
                    }
                } else {
                    failed += 1
                }
            }
            libraryTagging = LibraryNamingProgress(done: index + 1, total: queue.count, renamed: tagged)
            statusText = "Tagging \(index + 1) of \(queue.count)"
            // Tags are slow to make: saved as the run goes, so stopping or
            // quitting loses at most a few.
            if (index + 1) % 20 == 0 {
                do { try saveMetadata(metadata) } catch {
                    saveFailure = "Stopped: icons.meta.json could not be saved. \(error.localizedDescription)"
                    break
                }
            }
        }

        if saveFailure == nil {
            do { try saveMetadata(metadata) } catch {
                saveFailure = "Stopped: icons.meta.json could not be saved. \(error.localizedDescription)"
            }
        }
        // One ⌘Z takes the run's tags off again: only the part the run
        // wrote, so her own tags and the ones she removed since stay, and
        // icons renamed or trashed since are left alone. When she made
        // another change during the run, that change keeps the ⌘Z.
        var undoKept = true
        if !before.isEmpty {
            undoKept = registerUndo(ifUnchangedSince: undoMark) { [weak self] in
                guard let self else { return false }
                for (id, value) in before where self.isLive(id) {
                    self.metadata.tags[id] = (self.metadata.tags[id] ?? IconTags()).restoringAI(from: value ?? nil)
                    if self.metadata.tags[id]?.isEmpty == true { self.metadata.tags[id] = nil }
                }
                do { try self.saveMetadata(self.metadata); return true } catch {
                    self.statusText = "Can't undo: \(error.localizedDescription)"
                    return false
                }
            }
        }

        let processed = libraryTagging?.done ?? 0
        if let saveFailure {
            statusText = "\(saveFailure) \(tagged) tagged before that."
        } else if Task.isCancelled {
            statusText = "Stopped at \(processed) of \(queue.count), \(tagged) tagged. Run it again to carry on."
        } else if failed > 0 {
            statusText = "Library tagged: \(tagged) icons, \(failed) Apple Intelligence could not describe"
        } else {
            statusText = "Library tagged: \(tagged) icons"
        }
        if !undoKept {
            statusText += ". ⌘Z still undoes your last change; take a tag off by hand with its ×."
        }
    }

    /// The icon is still in the library under this name.
    func isLive(_ id: String) -> Bool {
        items.contains { $0.id == id }
            && FileManager.default.fileExists(atPath: collectionURL.appendingPathComponent("\(id)_1024.png").path)
    }
}
