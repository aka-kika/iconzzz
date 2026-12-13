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
    /// Those names, so she sees which ones change before the run.
    let renameNames: [String]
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
        metadata.tags[newID] = metadata.tags.removeValue(forKey: id)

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

    /// icons.meta.json could not be saved during a naming run, so the run
    /// stopped. `restored` says whether the icon renamed last went back
    /// under its old name.
    struct NamingSaveFailure: LocalizedError {
        let icon: String
        let underlying: Error
        let restored: Bool

        var errorDescription: String? {
            let reason = underlying.localizedDescription
            return restored
                ? "Stopped: icons.meta.json could not be saved, so \(icon) keeps its name. \(reason)"
                : "Stopped: icons.meta.json could not be saved and \(icon) could not be put back under its old name. \(reason)"
        }
    }

    /// Renames one icon for a naming run and saves straight away, so the
    /// files and icons.meta.json never disagree: a save that fails puts the
    /// files back under the old name and throws `NamingSaveFailure`. A move
    /// that fails throws its own error, with nothing changed.
    func renameAndSave(_ id: String, to suggestion: String) throws -> String {
        let newID = try moveIcon(id, to: suggestion)
        guard newID != id else { return id }
        do {
            try saveMetadata(metadata)
        } catch {
            throw NamingSaveFailure(icon: id, underlying: error, restored: revertRename(old: id, new: newID))
        }
        return newID
    }

    /// Moves an icon back to its old name and drops the alias the rename
    /// gave it. Does not save metadata.
    @discardableResult
    func revertRename(old: String, new: String) -> Bool {
        guard (try? moveIcon(new, to: old, keepAlias: false)) != nil else { return false }
        metadata.aliases[old]?.removeAll { $0 == new || $0 == old }
        if metadata.aliases[old]?.isEmpty == true {
            metadata.aliases[old] = nil
        }
        return true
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

        do {
            try backups.checkpoint("before rename selection")
        } catch {
            statusText = "Rename stopped: \(error.localizedDescription)"
            return
        }
        // An older undo would act on names this run is changing.
        clearUndo()
        isSuggestingName = true
        defer { isSuggestingName = false }

        let service = RenameSuggestionService()
        var renames: [(old: String, new: String)] = []
        var skipped = 0
        var saveFailure: String?

        for (index, item) in targets.enumerated() {
            statusText = "Naming \(index + 1) of \(targets.count)..."
            guard let suggestion = await service.suggestedName(forImageAt: item.imageURL) else {
                skipped += 1
                continue
            }
            metadata.descriptions[item.id] = suggestion
            do {
                // Saved before the next slow suggestion, so a quit mid-batch
                // leaves nothing under the old name.
                let newID = try renameAndSave(item.id, to: suggestion)
                if newID != item.id {
                    renames.append((item.id, newID))
                } else {
                    skipped += 1
                }
            } catch let failure as NamingSaveFailure {
                saveFailure = failure.localizedDescription
                break
            } catch {
                skipped += 1
            }
        }

        if saveFailure == nil {
            do {
                try saveMetadata(metadata)
            } catch {
                saveFailure = "Stopped: icons.meta.json could not be saved. \(error.localizedDescription)"
            }
        }
        await reload()
        registerRenameUndo(renames)
        if let saveFailure {
            statusText = renames.isEmpty ? saveFailure : "\(saveFailure) Renamed \(renames.count) before that."
        } else {
            statusText = skipped == 0
                ? "Renamed \(renames.count) icons"
                : "Renamed \(renames.count) icons, skipped \(skipped)"
        }
    }

    // MARK: - Just imported

    /// Names newly imported icons from their artwork, one at a time, after
    /// they are already in the grid. Each rename is saved at once, so a quit
    /// leaves every icon whole under one name or the other. Her own name
    /// always wins: an icon renamed, trashed, or whose Name field she is
    /// typing in is left as it is.
    func nameImportedIcons(_ ids: [String]) {
        importNamingQueue += ids.filter { !namingIDs.contains($0) }
        namingIDs.formUnion(ids)
        guard importNamingTask == nil else { return }
        importNamingTask = Task { [weak self] in
            await self?.runImportNaming()
            self?.importNamingTask = nil
        }
    }

    private func runImportNaming() async {
        let service = RenameSuggestionService()
        var renamed = 0
        while !importNamingQueue.isEmpty {
            let id = importNamingQueue.removeFirst()
            defer { namingIDs.remove(id) }
            if Task.isCancelled { continue }
            let imageURL = collectionURL.appendingPathComponent("\(id)_1024.png")
            guard items.contains(where: { $0.id == id }),
                  let suggestion = await service.suggestedName(forImageAt: imageURL) else { continue }
            // Looked at again after the slow part: she may have renamed,
            // trashed or started typing a name meanwhile.
            guard let item = items.first(where: { $0.id == id }) else { continue }
            if selectedID == id, cropDraftName != item.displayName { continue }
            metadata.descriptions[id] = suggestion
            do {
                if try renameAndSave(id, to: suggestion) != id {
                    renamed += 1
                    await reload()
                }
            } catch {
                // Moves roll back on failure; the icon keeps its file name.
            }
        }
        try? saveMetadata(metadata)
        if renamed > 0 {
            statusText = renamed == 1 ? "Named 1 new icon" : "Named \(renamed) new icons"
        }
    }

    // MARK: - The whole library

    var isNamingLibrary: Bool { libraryNamingTask != nil }

    /// What a run would do right now, for the confirmation prompt.
    func libraryNamingPlan() -> LibraryNamingPlan {
        let renamable = items.filter(isRenamableByLibraryRun)
        return LibraryNamingPlan(
            toRename: renamable.count,
            renameNames: renamable.map(\.displayName).sorted { $0.localizedStandardCompare($1) == .orderedAscending },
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
        guard libraryNamingTask == nil, libraryTaggingTask == nil else { return }
        if let reason = RenameSuggestionService.availability.explanation {
            statusText = reason
            return
        }
        do {
            try backups.checkpoint("before library naming")
        } catch {
            statusText = "Name Library stopped: \(error.localizedDescription)"
            return
        }
        // An older undo would act on names this run is changing, and a run
        // that renames nothing must not leave it for ⌘Z.
        clearUndo()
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
        let undoMark = undoGeneration
        let service = RenameSuggestionService()
        let queue = items.map { (id: $0.id, renamable: isRenamableByLibraryRun($0)) }
        let startedAt = Date()
        var renames: [(old: String, new: String)] = []
        var failed = 0
        // Set when icons.meta.json could not be saved: the run stops there.
        var saveFailure: String?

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

                if entry.renamable, let description {
                    // Files move, and the metadata on disk and the grid say so
                    // now, not twenty icons from now, so she can keep working
                    // on any icon while the run goes. A failed save stops the
                    // run with this icon back under its old name.
                    do {
                        let newID = try renameAndSave(entry.id, to: description)
                        if newID != entry.id {
                            renames.append((entry.id, newID))
                            await reload()
                        }
                    } catch let failure as NamingSaveFailure {
                        saveFailure = failure.localizedDescription
                        break
                    } catch {
                        // The move failed and was rolled back; the icon keeps its name.
                    }
                }
            }

            libraryNaming = LibraryNamingProgress(done: index + 1, total: queue.count, renamed: renames.count)
            statusText = "Naming \(index + 1) of \(queue.count) — \(renames.count) renamed"

            // Descriptions are cheap to lose but slow to make; save them as
            // the run goes, so stopping or quitting loses at most a few.
            if (index + 1) % 20 == 0 {
                do {
                    try saveMetadata(metadata)
                } catch {
                    saveFailure = "Stopped: icons.meta.json could not be saved. \(error.localizedDescription)"
                    break
                }
                writeRenameLog(renames, startedAt: startedAt)
                await reload()
            }
        }

        if saveFailure == nil {
            do {
                try saveMetadata(metadata)
            } catch {
                saveFailure = "Stopped: icons.meta.json could not be saved. \(error.localizedDescription)"
            }
        }
        writeRenameLog(renames, startedAt: startedAt)
        await reload()
        // A change she made during the run keeps its ⌘Z (see Tag Library).
        let undoKept = undoGeneration == undoMark
        if undoKept { registerRenameUndo(renames) }

        let processed = libraryNaming?.done ?? 0
        if let saveFailure {
            statusText = "\(saveFailure) \(renames.count) renamed before that."
        } else if Task.isCancelled {
            statusText = "Stopped at \(processed) of \(queue.count) — \(renames.count) renamed. Run it again to carry on."
        } else if failed > 0 {
            statusText = "Library named — \(renames.count) renamed, \(failed) Apple Intelligence could not describe"
        } else {
            statusText = "Library named — \(renames.count) renamed, the rest kept their names"
        }
        if !undoKept && !renames.isEmpty {
            statusText += ". ⌘Z still undoes your last change; the rename log has the old names."
        }
    }

    // MARK: - Undo and the paper trail

    /// One ⌘Z puts every name from the batch back. Descriptions stay: they
    /// are still true of the artwork. Nothing renamed leaves no undo.
    func registerRenameUndo(_ renames: [(old: String, new: String)]) {
        guard !renames.isEmpty else {
            clearUndo()
            return
        }
        registerUndo { [weak self] in
            guard let self else { return false }
            do {
                try self.backups.checkpoint("before undo rename")
            } catch {
                self.statusText = "Can't undo: \(error.localizedDescription)"
                return false
            }
            var stuck: [String] = []
            for rename in renames.reversed() where !self.revertRename(old: rename.old, new: rename.new) {
                stuck.append(rename.new)
            }
            do {
                try self.saveMetadata(self.metadata)
            } catch {
                await self.reload()
                self.statusText = "Names are back, but icons.meta.json could not be saved: \(error.localizedDescription)"
                return false
            }
            await self.reload()
            guard stuck.isEmpty else {
                let names = stuck.prefix(3).joined(separator: ", ") + (stuck.count > 3 ? "…" : "")
                self.statusText = "Undone, except \(stuck.count) that could not get their old name back: \(names)"
                return false
            }
            return true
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
