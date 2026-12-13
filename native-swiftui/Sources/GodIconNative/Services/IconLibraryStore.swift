import AppKit
import Foundation

@MainActor
final class IconLibraryStore: ObservableObject {
    @Published private(set) var items: [IconItem] = [] {
        didSet { searchIndex = nil; visibleCache = nil; itemsByIDCache = nil }
    }
    @Published var metadata: IconMetadata = .empty {
        didSet { searchIndex = nil; visibleCache = nil }
    }
    /// The grid's list, kept until one of its inputs changes: it was
    /// filtered, ranked and sorted again on every use, several times a redraw.
    private var visibleCache: [IconItem]?
    /// Icons by id, built once per change to `items` (sidebar counts asked for
    /// it per collection row, per redraw).
    private var itemsByIDCache: [String: IconItem]?
    var itemsByID: [String: IconItem] {
        if let itemsByIDCache { return itemsByIDCache }
        let built = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        itemsByIDCache = built
        return built
    }
    /// Search that reads a sentence (`IconSearch`), and each icon as it sees
    /// it, built once after items or metadata change rather than per keystroke.
    let search = IconSearch()
    private var searchIndex: [IconSearch.Document]? {
        didSet { rankedSearches = [:]; rankedOrder = [] }
    }
    /// The last few searches' rankings over the whole library, by query, so
    /// deleting a letter and typing it again does not rank everything anew.
    private var rankedSearches: [String: [String]] = [:]
    private var rankedOrder: [String] = []
    private static let rankedKept = 16
    @Published var selectedID: String?
    @Published var selectedIDs: Set<String> = []
    /// Where a Shift-click or Shift-arrow range starts: the icon last clicked
    /// without Shift, as in Finder.
    var selectionAnchorID: String?
    /// True after a click on empty grid space cleared the selection: a reload
    /// or a filter change then leaves it empty instead of picking the first icon.
    var keepsEmptySelection = false
    /// What the sidebar shows. Switching keeps the selected icon only when
    /// it is still on screen, so the inspector never shows an icon that is
    /// not in the grid.
    @Published var selection: LibraryFilter = .active {
        didSet {
            visibleCache = nil
            guard selection != oldValue else { return }
            UserDefaults.standard.set(selection.storageValue, forKey: Self.sidebarKey)
            keepSelectionVisible()
        }
    }
    @Published var statusText = "Loading..."
    /// The crop and name being edited live in their own object, watched
    /// only by the inspector: as the store's own published values, each
    /// slider step and each typed letter redrew the whole grid with every
    /// tile's menu (0.9.0 on a 700-icon library: 234 ms per slider step).
    let draft = CropDraft()
    var cropDraftName: String {
        get { draft.name }
        set { draft.name = newValue }
    }
    var cropSettings: CropSettings {
        get { draft.settings }
        set { draft.settings = newValue }
    }
    /// A different original picked with Start Over from Imported Original,
    /// held until Save. Selecting another icon drops it.
    @Published var cropDraftSource: URL?
    @Published private(set) var canUndo = false
    /// True while the on-device model is looking at an icon.
    @Published var isSuggestingName = false

    /// Name imported icons from what they look like, using Apple Intelligence.
    @Published var namesNewIconsWithAI: Bool {
        didSet { UserDefaults.standard.set(namesNewIconsWithAI, forKey: Self.aiNamingKey) }
    }

    private static let aiNamingKey = "namesNewIconsWithAI"
    private static let sidebarKey = "sidebarSelection"
    /// The sidebar row to bring back once the library has loaded.
    private var restoredSelection: LibraryFilter? = LibraryFilter(storageValue: UserDefaults.standard.string(forKey: "sidebarSelection"))

    /// True while an Icon Composer save is being rendered back in.
    @Published private(set) var isRenderingComposer = false
    /// Filters the grid by name, former names, description and source file.
    /// An icon the search hides stops being selected, so ⌘⌫, ⌘S and Export
    /// never act on one she cannot see.
    @Published var searchText = "" {
        didSet { visibleCache = nil; if searchText != oldValue { keepSelectionVisible() } }
    }
    /// The keyboard shortcut list is over the window.
    @Published var isShowingShortcuts = false
    /// The large crop editor (Space): the selected icon at window size.
    @Published var isShowingLargeEditor = false
    /// Remove Background is cutting (the preview shows that it works).
    @Published var isRemovingBackground = false
    /// Tiles per row right now, so the arrow keys can move up and down.
    var gridColumnCount = 1
    /// The colour bar's search, if any. Combines with the text search.
    @Published var colorQuery: ColorQuery? {
        didSet { visibleCache = nil; if colorQuery != oldValue { keepSelectionVisible() } }
    }
    /// Each icon's main colours, from `ColorIndex`. Filled in the background.
    @Published var colorProfiles: [String: [ColorSwatch]] = [:] {
        // Read colours can hide an icon a colour search was still showing.
        didSet { visibleCache = nil; if colorQuery != nil { keepSelectionVisible() } }
    }
    var colorIndexTask: Task<Void, Never>?
    /// The icons (id and revision) the colour profiles were last made for,
    /// and the ones a pass is making them for now: a reload that changed no
    /// icon starts no new pass (a naming run reloads after every rename).
    var colorIndexDoneKey: [String]?
    var colorIndexRunningKey: [String]?
    /// Set while the whole library is being named; drives the progress bar.
    @Published var libraryNaming: LibraryNamingProgress?
    var libraryNamingTask: Task<Void, Never>?
    /// Icons just imported that still wait for their Apple Intelligence name;
    /// their tiles show a quiet sign (Kika, 13 Dec: import "should feel
    /// almost instant", the name comes after).
    @Published var namingIDs: Set<String> = []
    var importNamingQueue: [String] = []
    var importNamingTask: Task<Void, Never>?
    /// The icons the grid is dragging, noted when the drag begins: a drop on
    /// a collection reads them here, as the drag itself carries pictures.
    var gridDrag: (ids: [String], at: Date)?
    /// Set while Tag Library runs; `renamed` counts the icons tagged.
    @Published var libraryTagging: LibraryNamingProgress?
    var libraryTaggingTask: Task<Void, Never>?

    /// The one-level undo. Returns false when it could not put things back,
    /// after saying why in the status line.
    private var undoAction: (() async -> Bool)?
    /// The on-disk modification date of icons.meta.json as of our last read or
    /// write. reload() only re-reads the file when it differs — i.e. when
    /// something outside the app changed it — so in-memory changes that have
    /// not been saved yet are never thrown away by a reload.
    private var metadataSyncDate: Date?
    /// The selected icon's name before moveIcon renamed it, until the next reload.
    var renamedSelectionName: String?
    /// icons.meta.json exists but the last attempt to read it failed. Nothing
    /// is saved over it until a reload reads it.
    private var metadataUnreadable = false
    /// The library folder from Settings is not there. Nothing is read from or
    /// written to it until it is back; the window asks where it went.
    @Published private(set) var libraryFolderMissing = false
    /// The "Library folder not found" alert is up.
    @Published var isShowingMissingLibrary = false
    /// icons.meta.json is damaged or missing and a backup can stand in: the
    /// window offers it once per launch.
    @Published var restoreOffer: MetadataRestoreOffer?
    /// Waiting for "Move to Trash?" to be answered: one icon or many.
    @Published var trashCandidates: [IconItem] = []
    /// The question came from the plain Delete key: it always asks, so it
    /// offers no "Do not ask again".
    @Published var trashQuestionAlwaysAsks = false
    private var hasOfferedRestore = false

    enum MetadataError: LocalizedError {
        case unreadable
        /// The file is gone but the gallery still has icons: it was moved,
        /// evicted to the cloud, or is still being copied back.
        case missing
        case libraryFolderMissing(String)
        /// The file on disk is newer than the one in memory: a restored
        /// backup, a sync from another Mac, or a hand edit.
        case changedOutside
        var errorDescription: String? {
            switch self {
            case .unreadable:
                "icons.meta.json could not be read, so nothing was saved over it. Quit and reopen iconzzz."
            case .missing:
                "icons.meta.json could not be found, though the library has icons. Nothing was saved, so names, crops and collections are safe. Put the file back (copies are in backups/metadata) and press ⌘R."
            case .libraryFolderMissing(let path):
                "Library folder not found: \(path). Connect the drive or choose the folder in Settings › Library."
            case .changedOutside:
                "icons.meta.json changed outside iconzzz, so nothing was saved over it. The newer file is read in now; make your last change again."
            }
        }
    }

    /// Settings key: lift the subject onto its own layer for new Icon Composer
    /// documents. On by default; falls back to one layer when there is no clear subject.
    static let splitLayersKey = "splitLayersForIconComposer"
    private var composerWatcher: IconComposerWatcher?
    private var composerRefreshTask: Task<Void, Never>?
    private var pendingComposerNames: Set<String> = []

    let rootURL: URL
    let collectionURL: URL
    let outputURL: URL
    let doneURL: URL
    let inputURL: URL
    let exportURL: URL
    let metadataURL: URL
    /// Where `.icon` documents live, one per icon that has been handed to
    /// Icon Composer.
    let composerURL: URL
    /// The uncropped picture each icon is cropped from.
    let originalsURL: URL
    /// Copies of the metadata taken before it is overwritten.
    let backups: MetadataBackups
    /// Rename logs, one per bulk naming run.
    let renameLogURL: URL
    /// Settings key: icon names the library naming run never replaces, even
    /// when they look machine-made (an icon kept under its file name on
    /// purpose). Empty unless set with `defaults write`.
    static let keptNamesKey = "namesKeptByLibraryRun"

    /// `rootURL` is for tests: a throwaway library. With `mustExist`, a folder
    /// that holds no library is reported missing instead of set up, as the
    /// folder picked in Settings is.
    init(rootURL root: URL? = nil, mustExist: Bool? = nil) {
        UserDefaults.standard.register(defaults: [Self.aiNamingKey: true])
        namesNewIconsWithAI = UserDefaults.standard.bool(forKey: Self.aiNamingKey)

        let rootURL = root ?? LibraryLocation.resolve()
        // The folder picked in Settings › Library was a library. If it is not
        // one now, the drive is unplugged or the folder moved: setting it up
        // would open an empty library and put new imports into it.
        let missing = (mustExist ?? LibraryLocation.isSavedLocation(rootURL)) && !LibraryLocation.isLibrary(rootURL)
        if !missing {
            LibraryLocation.prepare(rootURL)
        }
        self.rootURL = rootURL
        collectionURL = rootURL.appendingPathComponent("collection", isDirectory: true)
        outputURL = rootURL.appendingPathComponent("output", isDirectory: true)
        doneURL = rootURL.appendingPathComponent("done", isDirectory: true)
        inputURL = rootURL.appendingPathComponent("input", isDirectory: true)
        exportURL = rootURL.appendingPathComponent("export", isDirectory: true)
        metadataURL = rootURL.appendingPathComponent("icons.meta.json")
        composerURL = rootURL.appendingPathComponent("icon-composer", isDirectory: true)
        originalsURL = rootURL.appendingPathComponent("originals", isDirectory: true)
        backups = MetadataBackups(rootURL: rootURL, metadataURL: metadataURL)
        renameLogURL = rootURL
            .appendingPathComponent("backups", isDirectory: true)
            .appendingPathComponent("renames", isDirectory: true)
        libraryFolderMissing = missing
        isShowingMissingLibrary = missing
    }

    var selectedItem: IconItem? {
        guard let selectedID else { return nil }
        return items.first { $0.id == selectedID }
    }

    /// The selected icons the grid shows. A search or colour filter takes
    /// hidden ones out of the selection (`keepSelectionVisible`); this is the
    /// second guard.
    var selectedItems: [IconItem] {
        visibleItems.filter { selectedIDs.contains($0.id) }
    }


    var visibleItems: [IconItem] {
        if let visibleCache { return visibleCache }
        let built = buildVisibleItems()
        visibleCache = built
        return built
    }

    private func buildVisibleItems() -> [IconItem] {
        let base: [IconItem] = switch selection {
        case .all:
            items
        case .active:
            items.filter { !$0.isUsed }
        case .used:
            items.filter(\.isUsed)
        case .collection(let id):
            collectionItems(id)
        }

        let query = searchText.trimmingCharacters(in: .whitespaces)
        let matched: [IconItem]
        if query.isEmpty {
            matched = base
        } else {
            // Ranked best first: an exact name, then the most and best matches.
            let place = Dictionary(rankedIDs(for: query).enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
            matched = base.filter { place[$0.id] != nil }.sorted { place[$0.id]! < place[$1.id]! }
        }

        guard let colorQuery else { return matched }
        // Scored against each icon's colour profile. The slider is a loose
        // search, so its results come closest first; an exact swatch search
        // keeps the library's own order. Icons whose colours are not read yet
        // (just after launch, just imported) come last instead of vanishing.
        let scored = matched.compactMap { item -> (IconItem, Double)? in
            guard let profile = colorProfiles[item.id] else { return nil }
            let score = ColorIndex.score(profile, for: colorQuery)
            return score > 0 ? (item, score) : nil
        }
        let pending = matched.filter { colorProfiles[$0.id] == nil }
        // Words rank and colour only filters: with a search, its order stays.
        if case .free = colorQuery, query.isEmpty {
            return scored.sorted { $0.1 > $1.1 }.map(\.0) + pending
        }
        return scored.map(\.0) + pending
    }

    /// Keeps the selection on icons the grid shows: hidden ones drop out, and
    /// when the main one is hidden the first one shown takes its place.
    func keepSelectionVisible() {
        let visible = visibleItems
        if let selectedID, visible.contains(where: { $0.id == selectedID }) {
            selectedIDs.formIntersection(visible.map(\.id))
            return
        }
        if selectedID == nil, keepsEmptySelection {
            selectedIDs = []
            return
        }
        if let first = visible.first {
            select(first)
        } else {
            selectedID = nil
            selectedIDs = []
        }
    }

    /// The whole library ranked for a query, kept until the query, the icons
    /// or their metadata change.
    private func rankedIDs(for query: String) -> [String] {
        if let ids = rankedSearches[query] { return ids }
        let ids = search.rank(query, documents: searchDocuments())
        rankedSearches[query] = ids
        rankedOrder.append(query)
        if rankedOrder.count > Self.rankedKept {
            rankedSearches[rankedOrder.removeFirst()] = nil
        }
        return ids
    }

    /// Everything an icon can be found by: its name, the names it used to
    /// have, its tags, what Apple Intelligence sees in it, and the words of the
    /// file it came from.
    private func searchDocuments() -> [IconSearch.Document] {
        if let searchIndex { return searchIndex }
        let documents = items.map { item in
            search.document(
                id: item.id,
                name: item.displayName,
                formerNames: metadata.aliases[item.id] ?? [],
                description: metadata.descriptions[item.id],
                tags: metadata.tags[item.id],
                source: item.sourceFile
            )
        }
        searchIndex = documents
        return documents
    }

    func reload() async {
        // A rename has already moved the selection to the new id, which the
        // items from before this reload do not have yet; its old name tells
        // whether the Name field holds her typing or just the name.
        let previousName = selectedItem?.displayName ?? renamedSelectionName
        renamedSelectionName = nil
        do {
            try checkLibraryFolder()
            if metadataSyncDate == nil || metadataFileDate() != metadataSyncDate {
                metadata = try loadMetadata()
            }
            GridImageExists.forget()
            items = try loadItems(metadata: metadata)
            if let restored = restoredSelection {
                restoredSelection = nil
                if case .collection(let id) = restored, !metadata.collections.contains(where: { $0.id == id }) {
                    // The collection is gone; stay on Active.
                } else if restored != selection {
                    selection = restored
                }
            }
            let visible = visibleItems
            let visibleIDs = Set(visible.map(\.id))
            selectedIDs.formIntersection(visibleIDs)
            let previousSelectedID = selectedID
            if selectedID == nil ? !keepsEmptySelection : !visibleIDs.contains(selectedID ?? "") {
                // Only an icon the grid shows; the inspector never shows a hidden one.
                selectedID = visible.first?.id
            }
            if let selectedID {
                selectedIDs.insert(selectedID)
            }
            syncCropDraft(resetCrop: previousSelectedID != selectedID, previousName: previousName)
            statusText = ""
            refreshColorIndex()
        } catch {
            statusText = error.localizedDescription
            items = []
            selectedID = nil
            selectedIDs = []
            cropDraftName = ""
            cropSettings = .default
            offerRestoreIfUseful()
        }
    }

    /// Offers the newest backup when the metadata could not be read or is
    /// gone, once per launch.
    private func offerRestoreIfUseful() {
        guard metadataUnreadable, !hasOfferedRestore, let newest = backups.newestReadable() else { return }
        hasOfferedRestore = true
        restoreOffer = MetadataRestoreOffer(
            backup: newest.url,
            date: newest.date,
            fileMissing: !FileManager.default.fileExists(atPath: metadataURL.path)
        )
    }

    /// Puts the backup in place of icons.meta.json and opens the library.
    func restoreMetadata(from offer: MetadataRestoreOffer) async {
        restoreOffer = nil
        do {
            try backups.restore(offer.backup)
        } catch {
            statusText = "Could not restore the backup: \(error.localizedDescription)"
            return
        }
        metadataSyncDate = nil
        await reload()
        if !metadataUnreadable {
            statusText = "Restored icons.meta.json from the backup of \(offer.dateText)"
        }
    }

    func select(_ item: IconItem, modifiers: NSEvent.ModifierFlags = []) {
        keepsEmptySelection = false
        let visible = visibleItems
        if modifiers.contains(.shift),
           let anchor = selectionAnchorID ?? selectedID,
           let anchorIndex = visible.firstIndex(where: { $0.id == anchor }),
           let itemIndex = visible.firstIndex(where: { $0.id == item.id }) {
            // From the anchor to this icon; the anchor stays, so a second
            // Shift-click makes the range shorter or longer, as in Finder.
            let bounds = min(anchorIndex, itemIndex)...max(anchorIndex, itemIndex)
            selectedIDs = Set(visible[bounds].map(\.id))
            self.selectedID = item.id
            selectionAnchorID = anchor
            syncCropDraft(resetCrop: true)
            return
        }

        if modifiers.contains(.command) {
            if selectedIDs.contains(item.id) {
                selectedIDs.remove(item.id)
                if !selectedIDs.contains(selectedID ?? "") {
                    // The next one in grid order takes the inspector.
                    selectedID = visible.first(where: { selectedIDs.contains($0.id) })?.id
                }
                if selectedID == nil { keepsEmptySelection = true }
            } else {
                selectedIDs.insert(item.id)
                selectedID = item.id
                selectionAnchorID = item.id
            }
            syncCropDraft(resetCrop: true)
            return
        }

        selectedID = item.id
        selectedIDs = [item.id]
        selectionAnchorID = item.id
        syncCropDraft(resetCrop: true)
    }

    func toggleUsed(_ item: IconItem) async {
        let id = item.id
        let previous = metadata.used[id] ?? item.isUsed
        metadata.used[id] = !item.isUsed
        guard await persistAndReload(selecting: id) else {
            metadata.used[id] = previous
            return
        }
        registerUndo { [weak self] in
            guard let self else { return false }
            self.metadata.used[id] = previous
            return await self.persistAndReload(selecting: id)
        }
    }

    // MARK: - Undo (one level)

    func registerUndo(_ action: @escaping () async -> Bool) {
        undoAction = action
        canUndo = true
        undoGeneration += 1
    }

    /// Counts every change to the undo slot. A long run notes it at its start
    /// and takes the slot at its end only when nothing else took it meanwhile,
    /// so a Trash or a tag made during the run keeps its own ⌘Z.
    private(set) var undoGeneration = 0

    /// Registers `action` only if the slot is as it was at `mark`. Returns
    /// whether it did.
    @discardableResult
    func registerUndo(ifUnchangedSince mark: Int, _ action: @escaping () async -> Bool) -> Bool {
        guard undoGeneration == mark else { return false }
        registerUndo(action)
        return true
    }

    /// A change the older undo no longer fits: it could restore stale ids
    /// or files over it.
    func clearUndo() {
        undoAction = nil
        canUndo = false
        undoGeneration += 1
    }

    func undo() async {
        guard let action = undoAction else { return }
        clearUndo()
        if await action() {
            statusText = "Undone"
        }
    }

    func moveIconToTrash(_ item: IconItem) async {
        await moveIconsToTrash([item])
    }

    /// Everything an icon leaves on disk: the gallery image, the set of
    /// sizes, the export, the Icon Composer document and the original.
    private func trashableURLs(for item: IconItem) -> [URL] {
        [
            collectionURL.appendingPathComponent("\(item.id)_1024.png"),
            item.outputFolderURL,
            exportFolderURL(for: item),
            IconComposerService().documentURL(for: item.id, in: composerURL),
            item.originalURL
        ].compactMap { $0 }
    }

    /// Moves icons to the Finder Trash as one change: all of them go, or —
    /// when one file can't — none do. One ⌘Z brings them all back.
    func moveIconsToTrash(_ itemsToTrash: [IconItem]) async {
        var seen = Set<String>()
        let targets = itemsToTrash.filter { seen.insert($0.id).inserted }
        guard !targets.isEmpty else { return }
        let ids = targets.map(\.id)
        let idSet = Set(ids)

        /// What each icon had in the metadata, for the undo.
        struct Kept {
            let id: String
            let name: String?
            let source: String?
            let used: Bool?
            let crop: CropSettings?
            let description: String?
            let aliases: [String]?
            let tags: IconTags?
        }
        let kept = ids.map { id in
            Kept(id: id, name: metadata.names[id], source: metadata.sources[id], used: metadata.used[id],
                 crop: metadata.crops[id], description: metadata.descriptions[id], aliases: metadata.aliases[id],
                 tags: metadata.tags[id])
        }
        // Where each sat in a collection; put back lowest place first, so
        // icons that sat next to each other come back in their order.
        let memberships = ids.flatMap { id in
            collectionMemberships(of: id).map { (iconID: id, collectionID: $0.collectionID, index: $0.index) }
        }.sorted { $0.index < $1.index }
        // The icon after the trashed ones takes the selection, as in Photos.
        let visibleBefore = visibleItems
        let firstPlace = visibleBefore.firstIndex { idSet.contains($0.id) }
        let primaryBefore = selectedID

        do {
            try backups.checkpoint(ids.count == 1 ? "before trash \(ids[0])" : "before trash \(ids.count) icons")
        } catch {
            statusText = "Trash stopped: \(error.localizedDescription)"
            return
        }

        var trashedCount = 0
        var restorePairs: [(from: URL, to: URL)] = []
        // Trashed, but the Trash did not say where to.
        var untracked: [String] = []
        let metadataBefore = metadata
        do {
            for item in targets {
                for url in trashableURLs(for: item) where FileManager.default.fileExists(atPath: url.path) {
                    var trashedURL: NSURL?
                    try FileManager.default.trashItem(at: url, resultingItemURL: &trashedURL)
                    if let trashed = trashedURL as URL? {
                        restorePairs.append((from: trashed, to: url))
                    } else {
                        untracked.append(url.lastPathComponent)
                    }
                    trashedCount += 1
                }
            }

            for id in ids {
                metadata.names[id] = nil
                metadata.sources[id] = nil
                metadata.used[id] = nil
                metadata.crops[id] = nil
                metadata.descriptions[id] = nil
                metadata.aliases[id] = nil
                metadata.tags[id] = nil
                removeFromAllCollections(id)
            }

            try saveMetadata(metadata)
        } catch {
            // Half a trash leaves icons gone from the grid with their other
            // files and metadata still here, and nothing to undo. Everything
            // already in the Trash comes back instead.
            metadata = metadataBefore
            let fm = FileManager.default
            var stranded = untracked
            for pair in restorePairs.reversed() {
                if (try? fm.moveItem(at: pair.from, to: pair.to)) == nil {
                    stranded.append(pair.to.lastPathComponent)
                }
            }
            await reload()
            statusText = stranded.isEmpty
                ? "Trash failed, nothing was removed: \(error.localizedDescription)"
                : "Trash failed: \(error.localizedDescription) Still in the Trash: \(stranded.joined(separator: ", "))"
            return
        }
        selectedIDs.subtract(idSet)
        if let selectedID, idSet.contains(selectedID) {
            self.selectedID = nil
        }
        // The icon that followed the trashed ones, else the one before.
        if selectedIDs.isEmpty, let firstPlace {
            let left = visibleBefore.filter { !idSet.contains($0.id) }
            if !left.isEmpty {
                let next = left[min(firstPlace, left.count - 1)]
                selectedID = next.id
                selectedIDs = [next.id]
                selectionAnchorID = next.id
            }
        } else if selectedID == nil {
            selectedID = visibleBefore.first { selectedIDs.contains($0.id) }?.id
        }
        await reload()
        // reload() keeps the Name field for the same icon; a new one needs
        // its own name and crop.
        if selectedID != primaryBefore { syncCropDraft(resetCrop: true) }
        if ids.count > 1 {
            statusText = "Moved \(ids.count) icons to Trash"
        } else {
            statusText = trashedCount == 0 ? "Icon removed from metadata" : "Moved icon to Trash"
        }

        registerUndo { [weak self] in
            guard let self else { return false }
            // Something new may have taken a name since (an import, a
            // rename). Then nothing is restored: the icons stay in the
            // Trash and the new ones keep their files and metadata.
            let fm = FileManager.default
            guard restorePairs.allSatisfy({ fm.fileExists(atPath: $0.from.path) && !fm.fileExists(atPath: $0.to.path) }) else {
                self.statusText = ids.count == 1
                    ? "Can't undo: \(ids[0]) is in use again. The old icon is still in the Trash."
                    : "Can't undo: a name is in use again. The icons are still in the Trash."
                return false
            }
            var restored: [(from: URL, to: URL)] = []
            for pair in restorePairs {
                do {
                    try fm.moveItem(at: pair.from, to: pair.to)
                    restored.append(pair)
                } catch {
                    for done in restored.reversed() {
                        try? fm.moveItem(at: done.to, to: done.from)
                    }
                    self.statusText = "Can't undo: \(error.localizedDescription)"
                    return false
                }
            }
            for entry in kept {
                self.metadata.names[entry.id] = entry.name
                self.metadata.sources[entry.id] = entry.source
                self.metadata.used[entry.id] = entry.used
                self.metadata.crops[entry.id] = entry.crop
                self.metadata.descriptions[entry.id] = entry.description
                self.metadata.aliases[entry.id] = entry.aliases
                self.metadata.tags[entry.id] = entry.tags
            }
            for membership in memberships {
                self.restoreMemberships(of: membership.iconID, [(membership.collectionID, membership.index)])
            }
            do {
                try self.saveMetadata(self.metadata)
            } catch {
                await self.reload()
                self.statusText = "The files are back, but icons.meta.json could not be saved: \(error.localizedDescription)"
                return false
            }
            await self.reload()
            let back = self.visibleItems.map(\.id).filter(idSet.contains)
            self.selectedID = back.first ?? ids[0]
            self.selectedIDs = back.isEmpty ? [ids[0]] : Set(back)
            self.selectionAnchorID = self.selectedID
            self.keepsEmptySelection = false
            self.syncCropDraft(resetCrop: true)
            return true
        }
    }

    /// Settings key: Move to Trash asks first. On until "Do not ask again".
    static let confirmsTrashKey = "confirmsMoveToTrash"

    /// The "Move to Trash?" question: the icon's name, or how many.
    var trashConfirmationTitle: String {
        trashCandidates.count == 1
            ? "Move \u{201C}\(trashCandidates[0].displayName)\u{201D} to the Trash?"
            : "Move \(trashCandidates.count) Icons to the Trash?"
    }

    var trashConfirmationMessage: String {
        trashCandidates.count == 1
            ? "Its sizes, export and original go with it. ⌘Z puts it back until your next change; after that it is in the Finder Trash."
            : "Their sizes, exports and originals go with them. ⌘Z puts them all back until your next change; after that they are in the Finder Trash."
    }

    /// Every Move to Trash goes through here: it asks first unless she
    /// turned the question off, since the one undo is easily replaced.
    /// `alwaysAsk` is for the plain Delete key, the easy one to hit by
    /// accident: it asks even then.
    func requestTrash(_ items: [IconItem], alwaysAsk: Bool = false) {
        guard !items.isEmpty else { return }
        if alwaysAsk || UserDefaults.standard.object(forKey: Self.confirmsTrashKey) as? Bool ?? true {
            trashQuestionAlwaysAsks = alwaysAsk
            trashCandidates = items
        } else {
            Task { await moveIconsToTrash(items) }
        }
    }

    func requestTrash(_ item: IconItem) {
        requestTrash([item])
    }

    /// The icons a Trash or Remove acts on: the selection the grid shows.
    var actionItems: [IconItem] {
        let many = selectedItems
        return many.isEmpty ? [selectedItem].compactMap { $0 } : many
    }

    /// Puts the sliders back to the defaults — no zoom, centred, Apple's macOS 26
    /// icon roundness. Like every crop change it is a draft until Save.
    func resetSelectedCrop() {
        cropSettings = .default
    }

    func saveSelectedCrop() async -> Bool {
        guard let item = selectedItem else {
            statusText = "Select an icon first"
            return false
        }
        // A crop is one icon's: with several selected there is nothing to save.
        guard selectedIDs.count <= 1 else { return false }

        return await saveCrop(for: item, name: cropDraftName, settings: cropSettings)
    }

    func saveCrop(for item: IconItem, name: String, settings: CropSettings) async -> Bool {
        let clean = sanitizeName(name)
        guard !clean.isEmpty else {
            statusText = "Name required"
            return false
        }

        // A save is a new change, so an older one-level undo no longer fits
        // once it worked: it could restore stale ids or files over it. A save
        // that changed nothing keeps it.
        var moved = false
        do {
            // A new name moves the icon first — files, export, Icon Composer
            // document and metadata — so the render below lands on the new name
            // and nothing is left behind under the old one. The move picks a free
            // name, so saving under an existing icon's name no longer overwrites it.
            var id = item.id
            if clean != item.id {
                try backups.checkpoint("before rename \(item.id)")
                id = try moveIcon(item.id, to: clean)
                moved = id != item.id
                // The files are under the new name now; the metadata on disk
                // must say so before anything else can fail. If it cannot,
                // the files go back, so names, crop, tags and collections
                // still match them (as a batch rename does).
                if moved {
                    do { try saveMetadata(metadata) } catch {
                        let restored = revertRename(old: item.id, new: id)
                        moved = false
                        throw NamingSaveFailure(icon: item.id, underlying: error, restored: restored)
                    }
                }
            }

            let composer = IconComposerService()
            let document = composer.documentURL(for: id, in: composerURL)
            let hasDocument = composerOwnsArtwork(id)

            // A new name and nothing else: the move was the whole change. No
            // re-render, so the pixels, the date (the icon's place in the grid)
            // and an Icon Composer icon without Icon Composer installed all
            // stay as they were, and ⌘Z puts the old name back.
            let storedCrop = metadata.crops[id] ?? .default
            let cropUnchanged = settings == storedCrop || (settings.isDefault && storedCrop.isDefault)
            if moved, cropDraftSource == nil, hasDocument || cropUnchanged {
                await reload()
                selectedID = id
                selectedIDs = [id]
                cropDraftName = id
                registerRenameUndo([(old: item.id, new: id)])
                statusText = id == clean ? "Renamed" : "Renamed to \(id) — \(clean) was taken"
                return true
            }

            if hasDocument {
                // Icon Composer owns this icon's artwork. Re-cropping it would
                // mask an already-masked render and wipe the dark rendition, so
                // the save renders from the document instead.
                try composer.renderSet(
                    from: document,
                    name: id,
                    outputURL: outputURL,
                    collectionURL: collectionURL
                )
            } else {
                // The crop is always rendered from the original, never from the
                // previous result. A Start Over draft becomes the original now;
                // an icon without one gets its current gallery image, taken
                // before this render overwrites it.
                let original: URL
                if let draft = cropDraftSource {
                    original = try installOriginal(forID: id, from: draft, link: draft.path.hasPrefix(doneURL.path))
                } else {
                    original = try ensureOriginal(forID: id)
                }
                try IconCropRenderer().renderIconSet(
                    sourceURL: original,
                    name: id,
                    settings: settings,
                    outputURL: outputURL,
                    collectionURL: collectionURL
                )
            }

            // ⌘Z can take back a save that changed the crop and nothing else:
            // the original is kept, so the earlier crop renders from it again.
            // A save that renamed, started over or came from Icon Composer
            // stays without one (its files moved or its original changed).
            let earlierCrop = metadata.crops[id]
            let cropOnly = !moved && !hasDocument && cropDraftSource == nil
            clearUndo()
            metadata.names[id] = id
            // The whole crop is kept, for this icon alone, so it reopens exactly
            // as it was saved. Nothing is stored for the defaults.
            metadata.crops[id] = hasDocument || settings.isDefault ? nil : settings
            if cropOnly {
                registerUndo { [weak self] in
                    guard let self else { return false }
                    return await self.restoreCrop(earlierCrop, of: id)
                }
            }

            try saveMetadata(metadata)
            await reload()
            selectedID = id
            selectedIDs = [id]
            cropDraftName = id
            // Nothing is baked in any more: the preview now shows the original
            // with this same crop, so the sliders stay exactly where they were.
            cropSettings = settings
            cropDraftSource = nil
            statusText = id == clean ? "Saved" : "Saved as \(id) — \(clean) was taken"
            return true
        } catch {
            if moved {
                // Renamed but not rendered: show the icon under its new name.
                clearUndo()
                await reload()
                statusText = "Renamed, but the save failed: \(error.localizedDescription)"
            } else {
                statusText = error.localizedDescription
            }
            return false
        }
    }

    /// Renders `id` again from its original with `crop` (nil: the default)
    /// and keeps that crop: the undo of a crop save.
    private func restoreCrop(_ crop: CropSettings?, of id: String) async -> Bool {
        let settings = crop ?? .default
        do {
            let original = try ensureOriginal(forID: id)
            try IconCropRenderer().renderIconSet(
                sourceURL: original,
                name: id,
                settings: settings,
                outputURL: outputURL,
                collectionURL: collectionURL
            )
            metadata.crops[id] = settings.isDefault ? nil : settings
            try saveMetadata(metadata)
        } catch {
            statusText = "Could not undo the save: \(error.localizedDescription)"
            return false
        }
        await reload()
        if selectedID == id {
            cropSettings = settings
            cropDraftSource = nil
        }
        return true
    }

    /// The icons of a grid drag that began in the last half minute, once.
    func takeGridDrag() -> [String]? {
        defer { gridDrag = nil }
        guard let drag = gridDrag, Date().timeIntervalSince(drag.at) < 30, !drag.ids.isEmpty else { return nil }
        return drag.ids
    }

    func importImages(from urls: [URL]) async {
        let supportedExtensions = Set(["png", "jpg", "jpeg", "webp", "heic", "tif", "tiff"])
        let imageURLs = urls.filter { supportedExtensions.contains($0.pathExtension.lowercased()) }

        guard !imageURLs.isEmpty else {
            statusText = "Drop PNG, JPG, WebP, HEIC, or TIFF"
            return
        }
        // Files copied in now would have no metadata to land in, or would
        // start a new library where the old one is missing.
        if let writeBlocker {
            statusText = writeBlocker.localizedDescription
            return
        }

        statusText = "Importing \(imageURLs.count)..."
        var importedIDs: [String] = []
        var failedFiles: [String] = []
        let service = RenameSuggestionService()
        // Every icon shows at once under its cleaned file name; Apple
        // Intelligence names them afterwards, one by one (nameImportedIcons).
        let useAI = namesNewIconsWithAI && RenameSuggestionService.availability.isReady

        for sourceURL in imageURLs {
            var copiedURL: URL?
            do {
                let doneURL = try copySourceToDone(sourceURL, preferredName: sourceURL.lastPathComponent)
                copiedURL = doneURL
                let name = uniqueName(base: service.suggestedName(forFileName: sourceURL.lastPathComponent))

                try IconCropRenderer().renderIconSet(
                    sourceURL: doneURL,
                    name: name,
                    settings: .default,
                    outputURL: outputURL,
                    collectionURL: collectionURL
                )

                metadata.names[name] = name
                metadata.sources[name] = doneURL.lastPathComponent
                // The imported file is the original — a hard link, no extra disk.
                _ = try? installOriginal(forID: name, from: doneURL, link: true)
                importedIDs.append(name)
            } catch {
                // The copy in done/ is ours and nothing points at it.
                if let copiedURL { try? FileManager.default.removeItem(at: copiedURL) }
                failedFiles.append(sourceURL.lastPathComponent)
            }
        }

        // New icons can take names an older undo would restore into.
        if !importedIDs.isEmpty { clearUndo() }
        do {
            try saveMetadata(metadata)
            await reload()
            selectedID = importedIDs.first ?? selectedID
            if let selectedID {
                selectedIDs = [selectedID]
            }
            syncCropDraft(resetCrop: true)
            var imported = importedIDs.count == 1 ? "Imported 1 icon" : "Imported \(importedIDs.count) icons"
            if useAI, !importedIDs.isEmpty {
                imported += importedIDs.count == 1 ? "; naming it" : "; naming them"
            }
            if failedFiles.isEmpty {
                statusText = imported
            } else {
                let names = failedFiles.prefix(3).joined(separator: ", ") + (failedFiles.count > 3 ? "…" : "")
                statusText = "\(imported). Could not import \(failedFiles.count): \(names)"
            }
            if useAI { nameImportedIcons(importedIDs) }
        } catch {
            statusText = error.localizedDescription
        }
    }

    // MARK: - Icon Composer

    /// Hands the selected icon to Icon Composer, creating its `.icon` document
    /// the first time. From then on, saving there re-renders it here.
    func openInIconComposer(_ item: IconItem) async {
        if let reason = IconComposerService.unavailableReason {
            statusText = reason
            return
        }

        let service = IconComposerService()
        do {
            try FileManager.default.createDirectory(at: composerURL, withIntermediateDirectories: true)
            let isNew = !service.hasDocument(for: item.id, in: composerURL)
            let splitLayers = UserDefaults.standard.object(forKey: Self.splitLayersKey) as? Bool ?? true
            if isNew, splitLayers {
                statusText = "Looking for the subject..."
            }
            let document: URL
            let layout: IconComposerService.Layout
            // Said after the usual message when the artwork is not the crop.
            var sourceNote = ""
            if isNew {
                // Icon Composer masks the icon itself, so it gets the artwork
                // with this icon's crop but square corners, not the masked
                // gallery image. An icon from before 0.5.0 has no original:
                // the imported file in done/ goes instead, full frame, and
                // only when that is gone too the gallery image, corners and all.
                let source: URL
                let settings: CropSettings
                if let original = item.originalURL {
                    (source, settings) = (original, metadata.crops[item.id] ?? .default)
                } else if let imported = importedOriginalURL(forID: item.id) {
                    (source, settings) = (imported, .default)
                    sourceNote = ". Started from the imported file, full frame"
                } else {
                    (source, settings) = (item.imageURL, .default)
                    sourceNote = ". No uncropped original: its rounded corners may show under the glass rim"
                }
                let artwork = try IconCropRenderer().renderUnmasked(sourceURL: source, settings: settings)
                defer { try? FileManager.default.removeItem(at: artwork) }
                (document, layout) = try service.makeDocument(for: item.id, artwork: artwork, in: composerURL, split: splitLayers)
                // Creating the package is not a save in Icon Composer: dated
                // older than the renders, the watcher leaves the icon alone
                // until a real save.
                service.markAsRendered(name: item.id, documentsURL: composerURL, outputURL: outputURL)
            } else {
                (document, layout) = (service.documentURL(for: item.id, in: composerURL), .single)
            }
            service.open(document)
            if !isNew {
                statusText = "Opened \(item.displayName) in Icon Composer"
            } else if layout == .split {
                statusText = "Opened in Icon Composer as subject + plate — dark mode gets its own plate\(sourceNote)"
            } else {
                statusText = "Opened in Icon Composer as one layer — no clear subject to lift\(sourceNote)"
            }
            if isNew {
                await reload()
            }
        } catch {
            statusText = error.localizedDescription
        }
    }

    /// True once the icon's `.icon` document has been saved in Icon Composer
    /// and rendered back: from then on the document, not the crop, is the
    /// artwork. A document only handed over, never saved, does not count.
    func composerOwnsArtwork(_ id: String) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: IconComposerService().documentURL(for: id, in: composerURL).path)
            && fm.fileExists(atPath: outputURL.appendingPathComponent(id, isDirectory: true)
                .appendingPathComponent("\(id)_1024_dark.png").path)
    }

    /// Starts listening for saves in `icon-composer/`.
    func startWatchingIconComposer() {
        guard composerWatcher == nil, IconComposerService.isAvailable else { return }
        let watcher = IconComposerWatcher(rootURL: composerURL) { [weak self] names in
            Task { @MainActor [weak self] in
                self?.scheduleComposerRefresh(for: names)
            }
        }
        watcher.start()
        composerWatcher = watcher
    }

    /// Icon Composer writes a package in several steps, so a save arrives as a
    /// burst of events. Coalesce them and render once things have settled.
    /// Names gather here across a burst, so a second document saved within the
    /// wait does not push the first one out.
    private func scheduleComposerRefresh(for names: Set<String>) {
        pendingComposerNames.formUnion(names)
        composerRefreshTask?.cancel()
        composerRefreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, let self else { return }
            let names = self.pendingComposerNames
            self.pendingComposerNames.removeAll()
            await self.renderComposerDocuments(named: names)
        }
    }

    /// Re-renders the light and dark appearances of the named documents.
    func renderComposerDocuments(named names: Set<String>) async {
        let service = IconComposerService()
        // A rename moves the document, which FSEvents reports like a save.
        // Only re-render when the document is newer than its renders; a pure
        // move keeps both dates, so nothing is redrawn and the icon keeps its
        // place in the grid.
        let live = names.filter {
            service.hasDocument(for: $0, in: composerURL)
                && service.documentIsNewerThanRenders(name: $0, documentsURL: composerURL, outputURL: outputURL)
        }
        guard !live.isEmpty else {
            // A deleted document, or one that only moved. Reload so a deleted
            // one stops claiming a dark rendition it can no longer produce.
            await reload()
            return
        }

        isRenderingComposer = true
        defer { isRenderingComposer = false }

        var rendered = 0
        var failure: String?

        for name in live.sorted() {
            statusText = "Rendering \(name)..."
            do {
                try service.renderSet(
                    from: service.documentURL(for: name, in: composerURL),
                    name: name,
                    outputURL: outputURL,
                    collectionURL: collectionURL
                )
                rendered += 1
            } catch {
                failure = error.localizedDescription
            }
        }

        await reload()

        if let failure {
            statusText = failure
        } else {
            statusText = rendered == 1 ? "Updated from Icon Composer" : "Updated \(rendered) icons from Icon Composer"
        }
    }

    func exportSelected() async {
        guard let item = selectedItem else {
            statusText = "Select an icon first"
            return
        }
        await export(item)
    }

    func export(_ item: IconItem) async {
        // Already exported and unchanged since — don't re-export, just hand back the path.
        if hasCurrentExport(item) {
            copyExportPath(item)
            return
        }
        do {
            let exported = try IconExporter().export(
                iconName: item.id,
                sourceFolderURL: item.outputFolderURL,
                to: exportURL,
                composerDocument: item.composerDocumentURL
            )
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(exported.path, forType: .string)
            statusText = "Exported \(item.displayName) — path copied"
        } catch {
            statusText = "Export failed: \(error.localizedDescription)"
        }
    }

    /// True when a finished export exists for the icon and is at least as new
    /// as its rendered source — i.e. nothing has changed (re-crop/rename)
    /// since. An Icon Composer icon's export must also carry today's Mono tint.
    func hasCurrentExport(_ item: IconItem) -> Bool {
        let exportRoot = exportURL.appendingPathComponent(item.id, isDirectory: true)
        guard FileManager.default.fileExists(atPath: exportRoot.appendingPathComponent("AppIcon.icns").path) else { return false }
        if item.hasComposerDocument {
            // Made before the icon went through Icon Composer, it lacks the
            // dark set.
            if !FileManager.default.fileExists(atPath: exportRoot.appendingPathComponent("AppIcon-Dark.icns").path) {
                return false
            }
            if IconExporter.tintTag(in: exportRoot) != MonoTint.resolve().tag {
                return false
            }
        }
        // Dated by the .icns, the last thing an export writes. The folder's own
        // date moves when Finder writes a .DS_Store or a rename touches it.
        let source = collectionURL.appendingPathComponent("\(item.id)_1024.png")
        let exportDate = modificationDate(of: exportRoot.appendingPathComponent("AppIcon.icns"))
        let sourceDate = modificationDate(of: source)
        return exportDate >= sourceDate
    }

    func exportFolderURL(for item: IconItem) -> URL {
        exportURL.appendingPathComponent(item.id, isDirectory: true)
    }

    func copyExportPath(_ item: IconItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(exportFolderURL(for: item).path, forType: .string)
        statusText = "Copied export path"
    }

    private func modificationDate(of url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
    }

    func reveal(_ item: IconItem) {
        reveal(item.outputFolderURL)
    }

    func copyPath(_ item: IconItem) {
        copyPath(item.outputFolderURL)
    }

    func reveal(_ url: URL) {
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([url.deletingLastPathComponent()])
        }
    }

    func copyPath(_ url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.path, forType: .string)
        statusText = "Copied path"
    }

    func uniqueName(base rawBase: String) -> String {
        let cleaned = sanitizeName(rawBase)
        let base = cleaned.isEmpty ? "Icon" : cleaned
        var candidate = base
        var index = 2

        while isNameTaken(candidate) {
            candidate = "\(base) \(index)"
            index += 1
        }

        return candidate
    }

    /// A name is taken if any of the icon's homes already holds it. Compared
    /// case-insensitively, because the disk is.
    func isNameTaken(_ name: String) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: collectionURL.appendingPathComponent("\(name)_1024.png").path)
            || fm.fileExists(atPath: outputURL.appendingPathComponent(name, isDirectory: true).path)
            || fm.fileExists(atPath: exportURL.appendingPathComponent(name, isDirectory: true).path)
            || fm.fileExists(atPath: composerURL.appendingPathComponent("\(name).icon", isDirectory: true).path)
            || originalURL(forID: name) != nil
    }

    private func copySourceToDone(_ sourceURL: URL, preferredName: String) throws -> URL {
        try FileManager.default.createDirectory(at: doneURL, withIntermediateDirectories: true)
        let cleanName = sanitizeName((preferredName as NSString).deletingPathExtension)
        let ext = sourceURL.pathExtension
        let base = cleanName.isEmpty ? "Icon" : cleanName
        var candidate = doneURL.appendingPathComponent("\(base).\(ext)")
        var index = 2

        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = doneURL.appendingPathComponent("\(base)-\(index).\(ext)")
            index += 1
        }

        if sourceURL.path != candidate.path {
            try FileManager.default.copyItem(at: sourceURL, to: candidate)
        }

        return candidate
    }

    @discardableResult
    func persistAndReload(selecting id: String) async -> Bool {
        do {
            try saveMetadata(metadata)
            await reload()
            // Marking an icon Used in Active takes it off the grid; then the
            // selection moves on as reload() chose, like any hidden icon.
            guard visibleItems.contains(where: { $0.id == id }) else { return true }
            selectedID = id
            selectedIDs = [id]
            syncCropDraft(resetCrop: true)
            return true
        } catch {
            statusText = error.localizedDescription
            return false
        }
    }

    func syncCropDraft(resetCrop: Bool, previousName: String? = nil) {
        // A reload that keeps the same icon selected leaves a name she is
        // typing alone; only a different icon gets a fresh Name field.
        if resetCrop || previousName == nil || cropDraftName == previousName {
            cropDraftName = selectedItem?.displayName ?? ""
        }
        if resetCrop {
            // The icon's own crop, relative to its original — or the defaults.
            cropSettings = selectedID.flatMap { metadata.crops[$0] } ?? .default
            cropDraftSource = nil
        }
    }

    /// The file on disk is not the one last read or written here.
    var changedOutside: Bool {
        guard let metadataSyncDate, let date = metadataFileDate() else { return false }
        return date != metadataSyncDate
    }

    /// Reads a file changed outside the app, if it was. Cheap otherwise: the
    /// window calls it each time it becomes active.
    func reloadIfChangedOutside() async {
        if changedOutside { await reload() }
    }

    private func reloadAfterOutsideChange() async {
        await reload()
        statusText = MetadataError.changedOutside.localizedDescription
    }

    /// Read fresh each time: `URL.resourceValues` keeps the first answer on
    /// the URL, which hid every outside change from the date check.
    private func metadataFileDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: metadataURL.path))?[.modificationDate] as? Date
    }

    /// A missing library folder that has come back (the drive plugged in) is
    /// opened as usual; one still missing stops the load.
    private func checkLibraryFolder() throws {
        guard libraryFolderMissing else { return }
        if LibraryLocation.isLibrary(rootURL) {
            libraryFolderMissing = false
            isShowingMissingLibrary = false
            LibraryLocation.prepare(rootURL)
            return
        }
        throw MetadataError.libraryFolderMissing(rootURL.path)
    }

    /// Try Again in the "Library folder not found" alert. Asks once more
    /// while the folder is still missing; switching back to the app only
    /// retries quietly.
    func retryMissingLibrary() async {
        await reload()
        if libraryFolderMissing { isShowingMissingLibrary = true }
    }

    /// True when the gallery holds at least one icon.
    private func collectionHasIcons() -> Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: collectionURL.path)) ?? [])
            .contains { $0.hasSuffix("_1024.png") }
    }

    private func loadMetadata() throws -> IconMetadata {
        guard FileManager.default.fileExists(atPath: metadataURL.path) else {
            // A new library has no file yet. One whose gallery has icons lost
            // it: an empty file saved now would wipe every name, crop and
            // collection, and there is nothing for a backup to copy.
            if collectionHasIcons() {
                metadataUnreadable = true
                throw MetadataError.missing
            }
            metadataUnreadable = false
            return .empty
        }
        // Until the file has been read and decoded, the metadata in memory is
        // not the library's: saving it would replace the names, crops and
        // collections on disk with nothing. The sync date is taken only after
        // a good read, so a failed one is retried on the next reload.
        metadataUnreadable = true
        let date = metadataFileDate()
        let data = try Data(contentsOf: metadataURL)
        let decoded = try JSONDecoder().decode(IconMetadata.self, from: data)
        metadataSyncDate = date
        metadataUnreadable = false
        return decoded
    }

    /// The image a save renders from. Save must use the same image the preview
    /// displays; originals can have different padding/canvas.
    func sourceURL(forID id: String, sourceFile: String?) throws -> URL {
        let candidates: [URL] = [
            Optional(collectionURL.appendingPathComponent("\(id)_1024.png")),
            sourceFile.map { doneURL.appendingPathComponent($0) },
            sourceFile.map { inputURL.appendingPathComponent($0) }
        ].compactMap { $0 }

        for candidate in candidates where FileManager.default.fileExists(atPath: candidate.path) {
            return candidate
        }

        throw IconCropRenderer.RenderError.unreadableImage
    }

    /// Why nothing may be written to the library right now, if anything.
    var writeBlocker: MetadataError? {
        if libraryFolderMissing { return .libraryFolderMissing(rootURL.path) }
        if metadataUnreadable {
            return FileManager.default.fileExists(atPath: metadataURL.path) ? .unreadable : .missing
        }
        return nil
    }

    func saveMetadata(_ metadata: IconMetadata) throws {
        if let writeBlocker { throw writeBlocker }
        // Never write the copy in memory over a newer file: read that one in
        // instead, and let the change be made again on top of it.
        if changedOutside {
            Task { await reloadAfterOutsideChange() }
            throw MetadataError.changedOutside
        }
        backups.snapshot()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(metadata).write(to: metadataURL, options: .atomic)
        metadataSyncDate = metadataFileDate()
    }

    private func loadItems(metadata: IconMetadata) throws -> [IconItem] {
        guard FileManager.default.fileExists(atPath: collectionURL.path) else {
            return []
        }

        // One listing instead of a stat per icon — the library runs to hundreds.
        let originals = loadOriginals()
        let composerDocuments = Set(
            ((try? FileManager.default.contentsOfDirectory(atPath: composerURL.path)) ?? [])
                .filter { $0.hasSuffix(".icon") }
                .map { String($0.dropLast(".icon".count)) }
        )

        let files = try FileManager.default.contentsOfDirectory(
            at: collectionURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )

        return files
            .filter { $0.pathExtension.lowercased() == "png" && $0.lastPathComponent.hasSuffix("_1024.png") }
            .map { url in
                let id = String(url.deletingPathExtension().lastPathComponent.dropLast("_1024".count))
                // Read once (the listing prefetched both), used for the date
                // and the revision.
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                let outputFolder = outputURL.appendingPathComponent(id, isDirectory: true)

                // Only Icon Composer icons have a dark rendition; a cropped PNG
                // looks the same in both appearances. A document handed to Icon
                // Composer but never saved there has none yet, and the icon
                // stays an ordinary cropped one until that first save.
                var darkURL: URL?
                var documentURL: URL?
                if composerDocuments.contains(id) {
                    let candidate = outputFolder.appendingPathComponent("\(id)_1024_dark.png")
                    if FileManager.default.fileExists(atPath: candidate.path) {
                        darkURL = candidate
                        documentURL = composerURL.appendingPathComponent("\(id).icon", isDirectory: true)
                    }
                }

                return IconItem(
                    id: id,
                    displayName: metadata.names[id] ?? id,
                    imageURL: url,
                    imageRevision: Self.imageRevision(values),
                    outputFolderURL: outputFolder,
                    sourceFile: metadata.sources[id],
                    isUsed: metadata.used[id] ?? false,
                    modifiedAt: values?.contentModificationDate ?? .distantPast,
                    darkImageURL: darkURL,
                    composerDocumentURL: documentURL,
                    originalURL: originals[id.lowercased()]
                )
            }
            .sorted { left, right in
                // Active icons before used ones, then newest first so freshly
                // imported or re-saved icons land at the top of the grid.
                if left.isUsed != right.isUsed { return !left.isUsed }
                if left.modifiedAt != right.modifiedAt { return left.modifiedAt > right.modifiedAt }
                return left.displayName.localizedStandardCompare(right.displayName) == .orderedAscending
            }
    }

    func sanitizeName(_ value: String) -> String {
        let invalid = CharacterSet(charactersIn: #"<>:"/\|?*"#).union(.controlCharacters)
        return value
            .components(separatedBy: invalid)
            .joined(separator: "")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            // A leading dot hides the files, and the icon would vanish.
            .replacingOccurrences(of: #"^[.\s]+"#, with: "", options: .regularExpression)
    }

    private static func imageRevision(_ values: URLResourceValues?) -> String {
        let modified = values?.contentModificationDate?.timeIntervalSinceReferenceDate ?? 0
        let size = values?.fileSize ?? 0
        return "\(modified)-\(size)"
    }
}

/// A backup that can stand in for a damaged or missing icons.meta.json.
struct MetadataRestoreOffer: Equatable {
    let backup: URL
    let date: Date
    let fileMissing: Bool

    var dateText: String { date.formatted(date: .abbreviated, time: .shortened) }

    var title: String {
        fileMissing ? "icons.meta.json is missing" : "icons.meta.json can't be read"
    }

    var message: String {
        let kept = fileMissing ? "" : " The damaged file is kept in backups/metadata."
        let syncing = fileMissing ? " If it is only still syncing from the cloud, choose Not Now and press ⌘R once it is back." : ""
        return "It holds every icon's name, crop and collection. Restore the newest backup, from \(dateText)?\(kept)\(syncing)"
    }
}

/// The inspector's crop and name while they are being edited (see
/// `IconLibraryStore.draft`).
@MainActor
final class CropDraft: ObservableObject {
    @Published var settings = CropSettings.default
    @Published var name = ""
}
