import Foundation

/// Where a whole-library naming run has got to.
struct LibraryNamingProgress: Equatable {
    var done: Int
    var total: Int
    var renamed: Int
}

/// What a whole-library naming run would touch, for the confirmation prompt.
struct LibraryNamingPlan {
    /// Machine-made names that will be replaced by what the artwork shows.
    let toRename: Int
    /// Chosen names that stay; these only get a searchable description.
    let toKeep: Int
    /// Icons still to be looked at. A stopped run resumes where it left off.
    let toDescribe: Int
}

extension IconLibraryStore {

    // MARK: - Renaming without re-rendering

    /// Renames an icon everywhere it lives — gallery image, output set, export
    /// folder, Icon Composer document, metadata — by moving files, so no pixel
    /// is re-rendered and modification dates (the grid's sort order) survive.
    ///
    /// Picks a free name if `requested` is taken, and returns the name used.
    /// The old name is kept as an alias so search still finds the icon by it.
    /// Rolls every move back if any one of them fails. Does not save metadata:
    /// callers batch that.
    @discardableResult
    func moveIcon(_ id: String, to requested: String, keepAlias: Bool = true) throws -> String {
        let clean = sanitizeName(requested)
        guard !clean.isEmpty else { throw RenameError.emptyName }
        guard clean != id else { return id }
        // A change of case only. The disk sees "vera" and "Vera" as the same
        // file, so the name would look taken; go through a free name instead.
        if clean.lowercased() == id.lowercased() {
            let temporary = try moveIcon(id, to: uniqueName(base: "\(clean) renaming"), keepAlias: false)
            do {
                return try moveIcon(temporary, to: clean, keepAlias: false)
            } catch {
                _ = try? moveIcon(temporary, to: id, keepAlias: false)
                throw error
            }
        }
        // Already this name with a collision number ("Blue Leaf 2" asked to be
        // "Blue Leaf") while that name is still taken: moving would only swap
        // one number for another. When the name is free, it moves.
        if isNameTaken(clean), id.lowercased().range(
            of: "^" + NSRegularExpression.escapedPattern(for: clean.lowercased()) + " \\d+$",
            options: .regularExpression
        ) != nil {
            return id
        }

        let newID = uniqueName(base: clean)
        let fm = FileManager.default
        var moves: [(from: URL, to: URL)] = []

        func move(_ from: URL, _ to: URL) throws {
            guard fm.fileExists(atPath: from.path) else { return }
            try fm.moveItem(at: from, to: to)
            moves.append((from, to))
        }

        do {
            try move(
                collectionURL.appendingPathComponent("\(id)_1024.png"),
                collectionURL.appendingPathComponent("\(newID)_1024.png")
            )

            // The output set: the folder, then every file named after the icon
            // inside it (the light and dark sizes).
            let newOutput = outputURL.appendingPathComponent(newID, isDirectory: true)
            try move(outputURL.appendingPathComponent(id, isDirectory: true), newOutput)
            for file in (try? fm.contentsOfDirectory(at: newOutput, includingPropertiesForKeys: nil)) ?? []
            where file.lastPathComponent.hasPrefix("\(id)_") {
                let suffix = file.lastPathComponent.dropFirst(id.count)
                try move(file, newOutput.appendingPathComponent("\(newID)\(suffix)"))
            }

            // The export folder keeps generic AppIcon.* names, except for a
            // copied .icon document.
            let newExport = exportURL.appendingPathComponent(newID, isDirectory: true)
            try move(exportURL.appendingPathComponent(id, isDirectory: true), newExport)
            try move(
                newExport.appendingPathComponent("\(id).icon", isDirectory: true),
                newExport.appendingPathComponent("\(newID).icon", isDirectory: true)
            )

            try move(
                composerURL.appendingPathComponent("\(id).icon", isDirectory: true),
                composerURL.appendingPathComponent("\(newID).icon", isDirectory: true)
            )

            if let original = originalURL(forID: id) {
                try move(original, originalsURL.appendingPathComponent("\(newID).\(original.pathExtension)"))
            }
        } catch {
            for step in moves.reversed() {
                try? fm.moveItem(at: step.to, to: step.from)
            }
            throw error
        }

        let formerName = metadata.names[id] ?? id
        metadata.names[id] = nil
        metadata.names[newID] = newID
        metadata.sources[newID] = metadata.sources.removeValue(forKey: id)
        metadata.used[newID] = metadata.used.removeValue(forKey: id)
        metadata.crops[newID] = metadata.crops.removeValue(forKey: id)
        metadata.descriptions[newID] = metadata.descriptions.removeValue(forKey: id)

        var aliases = metadata.aliases.removeValue(forKey: id) ?? []
        if keepAlias, !aliases.contains(formerName) {
            aliases.append(formerName)
        }
        aliases.removeAll { $0 == newID }
        metadata.aliases[newID] = aliases.isEmpty ? nil : aliases
        rekeyCollections(from: id, to: newID)

        if selectedID == id {
            renamedSelectionName = renamedSelectionName ?? formerName
            selectedID = newID
        }
        if selectedIDs.remove(id) != nil { selectedIDs.insert(newID) }

        return newID
    }

    enum RenameError: LocalizedError {
        case emptyName

        var errorDescription: String? {
            switch self {
            case .emptyName: "Name required"
            }
        }
    }

    // MARK: - One icon at a time

    /// Fills the Name field from what the selected icon looks like. Does not
    /// touch any file — she still presses Save.
    func suggestNameForSelected() async {
        guard let item = selectedItem else {
            statusText = "Select an icon first"
            return
        }

        if let reason = RenameSuggestionService.availability.explanation {
            statusText = reason
            return
        }

        isSuggestingName = true
        defer { isSuggestingName = false }
        statusText = "Looking at \(item.displayName)..."

        guard let name = await RenameSuggestionService().suggestedName(forImageAt: item.imageURL) else {
            statusText = "Apple Intelligence had no name for this one"
            return
        }

        metadata.descriptions[item.id] = name
        // She may have moved on while the model was looking; the name belongs
        // to the icon it was made for, not to whatever is selected now.
        guard selectedID == item.id else {
            statusText = "Suggested \(name) for \(item.displayName)"
            return
        }
        cropDraftName = name
        statusText = "Suggested \(name) — press Save to apply"
    }

    /// Renames every selected icon from its artwork. Moves files rather than
    /// re-rendering them, so the icons keep their place in the grid.
    func renameSelectedWithAI() async {
        let targets = selectedItems
        guard !targets.isEmpty else {
            statusText = "Select icons first"
            return
        }

        if let reason = RenameSuggestionService.availability.explanation {
            statusText = reason
            return
        }

        isSuggestingName = true
        defer { isSuggestingName = false }
        backups.checkpoint("before rename selection")

        let service = RenameSuggestionService()
        var renames: [(old: String, new: String)] = []
        var skipped = 0

        for (index, item) in targets.enumerated() {
            statusText = "Naming \(index + 1) of \(targets.count)..."
            guard let suggestion = await service.suggestedName(forImageAt: item.imageURL) else {
                skipped += 1
                continue
            }
            metadata.descriptions[item.id] = suggestion
            do {
                let newID = try moveIcon(item.id, to: suggestion)
                if newID != item.id {
                    renames.append((item.id, newID))
                    // The files are under the new name now; the metadata on
                    // disk must say so before the next slow suggestion, so a
                    // quit mid-batch leaves nothing under the old name.
                    try? saveMetadata(metadata)
                } else {
                    skipped += 1
                }
            } catch {
                skipped += 1
            }
        }

        try? saveMetadata(metadata)
        await reload()
        registerRenameUndo(renames)
        statusText = skipped == 0
            ? "Renamed \(renames.count) icons"
            : "Renamed \(renames.count) icons, skipped \(skipped)"
    }

    // MARK: - The whole library

    var isNamingLibrary: Bool { libraryNamingTask != nil }

    /// What a run would do right now, for the confirmation prompt.
    func libraryNamingPlan() -> LibraryNamingPlan {
        let renamable = items.filter(isRenamableByLibraryRun)
        return LibraryNamingPlan(
            toRename: renamable.count,
            toKeep: items.count - renamable.count,
            toDescribe: items.filter { metadata.descriptions[$0.id] == nil }.count
        )
    }

    /// Only names nobody chose get replaced, and none listed under
    /// `keptNamesKey`.
    private func isRenamableByLibraryRun(_ item: IconItem) -> Bool {
        let kept = UserDefaults.standard.stringArray(forKey: Self.keptNamesKey) ?? []
        return !kept.contains(item.id) && RenameSuggestionService.isMachineGenerated(item.id)
    }

    /// Looks at every icon. Machine-made names are replaced by what the
    /// artwork shows; chosen names stay, and every icon gets a searchable
    /// description. Stoppable, and resumable — descriptions already made are
    /// not asked for again.
    func startLibraryNaming() {
        guard libraryNamingTask == nil else { return }
        if let reason = RenameSuggestionService.availability.explanation {
            statusText = reason
            return
        }
        backups.checkpoint("before library naming")
        libraryNamingTask = Task { [weak self] in
            await self?.runLibraryNaming()
            self?.libraryNamingTask = nil
            self?.libraryNaming = nil
        }
    }

    func stopLibraryNaming() {
        libraryNamingTask?.cancel()
        statusText = "Stopping..."
    }

    private func runLibraryNaming() async {
        let service = RenameSuggestionService()
        let queue = items.map { (id: $0.id, renamable: isRenamableByLibraryRun($0)) }
        let startedAt = Date()
        var renames: [(old: String, new: String)] = []
        var failed = 0

        libraryNaming = LibraryNamingProgress(done: 0, total: queue.count, renamed: 0)

        for (index, entry) in queue.enumerated() {
            if Task.isCancelled { break }

            // She can keep working during a run; an icon trashed or renamed
            // since the run started is simply skipped.
            let imageURL = collectionURL.appendingPathComponent("\(entry.id)_1024.png")
            if FileManager.default.fileExists(atPath: imageURL.path) {
                var description = metadata.descriptions[entry.id]
                if description == nil {
                    description = await service.suggestedName(forImageAt: imageURL)
                    if let description {
                        metadata.descriptions[entry.id] = description
                    } else {
                        failed += 1
                    }
                }

                if entry.renamable, let description,
                   let newID = try? moveIcon(entry.id, to: description), newID != entry.id {
                    renames.append((entry.id, newID))
                    // Files have moved; the metadata on disk and the grid must
                    // say so now, not twenty icons from now, so she can keep
                    // working on any icon while the run goes.
                    try? saveMetadata(metadata)
                    await reload()
                }
            }

            libraryNaming = LibraryNamingProgress(done: index + 1, total: queue.count, renamed: renames.count)
            statusText = "Naming \(index + 1) of \(queue.count) — \(renames.count) renamed"

            // Descriptions are cheap to lose but slow to make; save them as
            // the run goes, so stopping or quitting loses at most a few.
            if (index + 1) % 20 == 0 {
                try? saveMetadata(metadata)
                writeRenameLog(renames, startedAt: startedAt)
                await reload()
            }
        }

        try? saveMetadata(metadata)
        writeRenameLog(renames, startedAt: startedAt)
        await reload()
        registerRenameUndo(renames)

        let processed = libraryNaming?.done ?? 0
        if Task.isCancelled {
            statusText = "Stopped at \(processed) of \(queue.count) — \(renames.count) renamed. Run it again to carry on."
        } else if failed > 0 {
            statusText = "Library named — \(renames.count) renamed, \(failed) Apple Intelligence could not describe"
        } else {
            statusText = "Library named — \(renames.count) renamed, the rest kept their names"
        }
    }

    // MARK: - Undo and the paper trail

    /// One ⌘Z puts every name from the batch back. Descriptions stay: they
    /// are still true of the artwork.
    func registerRenameUndo(_ renames: [(old: String, new: String)]) {
        guard !renames.isEmpty else { return }
        registerUndo { [weak self] in
            guard let self else { return }
            self.backups.checkpoint("before undo rename")
            for rename in renames.reversed() {
                if (try? self.moveIcon(rename.new, to: rename.old, keepAlias: false)) != nil {
                    self.metadata.aliases[rename.old]?.removeAll { $0 == rename.new || $0 == rename.old }
                    if self.metadata.aliases[rename.old]?.isEmpty == true {
                        self.metadata.aliases[rename.old] = nil
                    }
                }
            }
            try? self.saveMetadata(self.metadata)
            await self.reload()
        }
    }

    /// Writes old → new for the run to `backups/renames/`, so a batch can be
    /// traced or reversed even after the undo slot has moved on.
    private func writeRenameLog(_ renames: [(old: String, new: String)], startedAt: Date) {
        guard !renames.isEmpty else { return }
        try? FileManager.default.createDirectory(at: renameLogURL, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH-mm-ss"
        let file = renameLogURL.appendingPathComponent("renames.\(formatter.string(from: startedAt)).json")

        let entries = renames.map { ["old": $0.old, "new": $0.new] }
        guard let data = try? JSONSerialization.data(
            withJSONObject: entries,
            options: [.prettyPrinted, .sortedKeys]
        ) else { return }
        try? data.write(to: file, options: .atomic)
    }
}
