import SwiftUI

/// The system frame around the icons: a sidebar (library, collections,
/// colour), the grid, a hideable inspector, and a customizable toolbar.
struct ContentView: View {
    @EnvironmentObject private var store: IconLibraryStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var isConfirmingLibraryNaming = false
    @State private var namingPlan: LibraryNamingPlan?
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @AppStorage("showInspector") private var showInspector = true
    @AppStorage(LookSwitcher.monoKey) private var isMono = false
    @AppStorage("gridIconSize") private var gridIconSize = IconGridMetrics.defaultSize
    @FocusState private var isSearchFocused: Bool
    @State private var renaming: IconCollection?
    @State private var renameText = ""
    /// A new collection waits for its name: Cancel makes none.
    @State private var isNamingNewCollection = false
    @State private var newCollectionIDs: [String] = []
    @State private var newCollectionName = ""
    /// Set when a narrow window folded the sidebar or inspector away, so
    /// widening it brings them back — but never undoes a choice you made.
    @State private var sidebarFoldedByWidth = false
    /// Hidden for room only; `showInspector` (your choice) is left alone.
    @State private var inspectorFolded = false
    @State private var lastWidth: CGFloat = 0
    @State private var renameTargetID: String?
    /// "Do not ask again" in the Move to Trash question.
    @AppStorage(IconLibraryStore.confirmsTrashKey) private var confirmsTrash = true
    private var trashQuestionSuppressed: Binding<Bool> {
        Binding(get: { !confirmsTrash }, set: { confirmsTrash = !$0 })
    }
    /// The release notes on show: once after an update, or from the Help menu.
    @State private var whatsNew: [WhatsNew.Line]?

    var body: some View {
        handlingCommands(library)
            .alert("Name the library with Apple Intelligence?", isPresented: $isConfirmingLibraryNaming, presenting: namingPlan) { _ in
                Button("Name Library") { store.startLibraryNaming() }
                Button("Cancel", role: .cancel) { }
            } message: { plan in
                Text(namingMessage(for: plan))
            }
            .alert("Rename Collection", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $renameText)
                Button("Rename") {
                    if let id = renameTargetID { store.renameCollection(id, to: renameText) }
                }
                Button("Cancel", role: .cancel) { }
            }
            .alert("New Collection", isPresented: $isNamingNewCollection) {
                TextField("Name", text: $newCollectionName)
                Button("Create") {
                    let name = newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let collection = store.newCollection(named: name.isEmpty ? nil : name, with: newCollectionIDs)
                    // Opened only when it was saved; a failed save keeps none.
                    if newCollectionIDs.isEmpty, store.metadata.collections.contains(where: { $0.id == collection.id }) {
                        store.selection = .collection(collection.id)
                    }
                }
                Button("Cancel", role: .cancel) { }
            }
            // The library folder from Settings is gone: an unplugged drive or a
            // moved folder. Nothing is set up in its place.
            .alert("Library folder not found", isPresented: $store.isShowingMissingLibrary) {
                Button("Try Again") { Task { await store.retryMissingLibrary() } }
                Button("Choose Folder…") { LibraryLocation.chooseNewLocation(current: store.rootURL) }
                Button("Not Now", role: .cancel) { }
            } message: {
                Text("iconzzz can't find the library at \(store.rootURL.path). If it is on a drive, connect it and try again. Nothing was changed.")
            }
            .confirmationDialog(
                store.trashConfirmationTitle,
                isPresented: Binding(get: { store.trashCandidate != nil }, set: { if !$0 { store.trashCandidate = nil } }),
                presenting: store.trashCandidate
            ) { item in
                Button("Move to Trash", role: .destructive) { Task { await store.moveIconToTrash(item) } }
                Button("Cancel", role: .cancel) { }
            } message: { _ in
                Text("Its sizes, export and original go with it. ⌘Z puts it back until your next change; after that it is in the Finder Trash.")
            }
            .dialogSuppressionToggle(isSuppressed: trashQuestionSuppressed)
            // A damaged or missing icons.meta.json, with a backup to stand in.
            .alert(
                store.restoreOffer?.title ?? "",
                isPresented: Binding(get: { store.restoreOffer != nil }, set: { if !$0 { store.restoreOffer = nil } }),
                presenting: store.restoreOffer
            ) { offer in
                Button("Restore Backup") { Task { await store.restoreMetadata(from: offer) } }
                Button("Not Now", role: .cancel) { }
            } message: { offer in
                Text(offer.message)
            }
            .onChange(of: renaming) {
                // Kept apart: the alert clears `renaming` as it closes.
                if let collection = renaming {
                    renameText = collection.name
                    renameTargetID = collection.id
                }
            }
            .task {
                store.startWatchingIconComposer()
                if WhatsNew.shouldShow() {
                    whatsNew = WhatsNew.notes(for: WhatsNew.currentVersion)
                }
            }
            .sheet(isPresented: Binding(get: { whatsNew != nil }, set: { if !$0 { whatsNew = nil; WhatsNew.markSeen() } })) {
                WhatsNewSheet(appName: "iconzzz", lines: whatsNew ?? []) {
                    whatsNew = nil
                    WhatsNew.markSeen()
                }
            }
            .overlay {
                if store.isShowingShortcuts {
                    ShortcutsOverlay()
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: store.isShowingShortcuts)
            // What the app just did shows in the subtitle for a few seconds,
            // then the subtitle goes back to the count.
            .task(id: store.statusText) {
                let shown = store.statusText
                guard !shown.isEmpty else { return }
                try? await Task.sleep(for: .seconds(5))
                if store.statusText == shown, store.libraryNaming == nil, !Self.isProblem(shown) {
                    store.statusText = ""
                }
            }
            // A collection removed elsewhere (an undo, a restored backup)
            // leaves the sidebar on Active instead of on nothing.
            .onChange(of: store.collections) {
                if let id = store.selection.collectionID, !store.collections.contains(where: { $0.id == id }) {
                    store.selection = .active
                }
            }
            .onChange(of: scenePhase) { _, phase in
                // If the first load came back empty (e.g. the macOS Documents-access
                // prompt was still pending), retry once the app is active again.
                if phase == .active, store.items.isEmpty {
                    Task { await store.reload() }
                }
            }
    }

    private var library: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            LibrarySidebar(renaming: $renaming)
                .navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 280)
        } detail: {
            IconGridView()
                .navigationTitle(title)
                .navigationSubtitle(subtitle)
                .toolbar(id: "library") { toolbar }
                .inspector(isPresented: Binding(get: { inspectorShown }, set: { shown in
                    showInspector = shown
                    inspectorFolded = false
                })) {
                    InspectorView()
                        .inspectorColumnWidth(min: 280, ideal: 320, max: 400)
                }
        }
        // In the sidebar, not the toolbar: a search field in a customizable
        // toolbar crashes AppKit when Customize Toolbar opens (seen in Pallet).
        .searchable(text: $store.searchText, placement: .sidebar, prompt: "Name or what it shows")
        .searchFocused($isSearchFocused)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { fold(toWidth: $0) }
    }

    // MARK: - Toolbar

    /// Right-click the toolbar (or View › Customize Toolbar) to add, remove or
    /// move items. No search field in here — see `library`.
    @ToolbarContentBuilder
    private var toolbar: some CustomizableToolbarContent {
        ToolbarItem(id: "import", placement: .primaryAction) {
            Button("Import Images", systemImage: "plus") {
                NotificationCenter.default.post(name: .importImages, object: nil)
            }
            .help("Import images (⇧⌘I) — or drop or paste them on the grid")
        }
        ToolbarItem(id: "look", placement: .primaryAction) {
            Picker("Look", selection: lookBinding) {
                ForEach(IconLook.allCases) { look in
                    Text(look.rawValue).tag(look)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .help("Default, Dark or Mono for every icon (Space steps through them)")
        }
        ToolbarItem(id: "gridSize", placement: .primaryAction) {
            ControlGroup {
                Button("Smaller Icons", systemImage: "minus.magnifyingglass") {
                    gridIconSize = max(IconGridMetrics.minimumSize, gridIconSize - IconGridMetrics.sizeStep)
                }
                .help("Make icons smaller (⌘-)")
                Button("Larger Icons", systemImage: "plus.magnifyingglass") {
                    gridIconSize = min(IconGridMetrics.maximumSize, gridIconSize + IconGridMetrics.sizeStep)
                }
                .help("Make icons larger (⌘+)")
            } label: {
                Label("Icon Size", systemImage: "square.grid.3x3")
            }
        }
        .defaultCustomization(.hidden)
        ToolbarItem(id: "reload", placement: .primaryAction) {
            Button("Reload Library", systemImage: "arrow.clockwise") {
                Task { await store.reload() }
            }
            .help("Reload the library (⌘R)")
        }
        .defaultCustomization(.hidden)
        ToolbarItem(id: "inspector", placement: .primaryAction) {
            Button(inspectorShown ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.trailing") {
                toggleInspector()
            }
            .help(inspectorShown ? "Hide the inspector (⌥⌘I)" : "Show the inspector (⌥⌘I)")
        }
    }

    private var lookBinding: Binding<IconLook> {
        Binding {
            isMono ? .mono : (colorScheme == .dark ? .dark : .standard)
        } set: { look in
            LookSwitcher.apply(look)
        }
    }

    // MARK: - Title and subtitle

    /// Messages that say something went wrong stay until the next message.
    private static func isProblem(_ message: String) -> Bool {
        let lower = message.lowercased()
        return ["fail", "could not", "couldn't", "can't", "cannot", "error", "not found", "denied"].contains { lower.contains($0) }
    }

    private var title: String {
        switch store.selection {
        case .active: "Active"
        case .all: "All Icons"
        case .used: "Used"
        case .collection: store.currentCollection?.name ?? "Collection"
        }
    }

    /// Naming progress, then whatever the app just did, then the count.
    private var subtitle: String {
        if let progress = store.libraryNaming {
            return "Naming \(progress.done) of \(progress.total)"
        }
        if !store.statusText.isEmpty {
            return store.statusText
        }
        let total = store.count(for: store.selection)
        let shown = store.visibleItems.count
        var text = shown == total
            ? "\(total) \(total == 1 ? "icon" : "icons")"
            : "\(shown) of \(total) icons"
        // Named here because the search field folds away with the sidebar.
        if !store.searchText.isEmpty {
            text += " matching \u{201C}\(store.searchText)\u{201D}"
        }
        if store.colorQuery != nil {
            text += " · by colour"
        }
        if store.selectedIDs.count > 1 {
            text += " · \(store.selectedIDs.count) selected"
        }
        return text
    }

    // MARK: - Folding to the window width

    private var inspectorShown: Bool { showInspector && !inspectorFolded }

    /// Below 980 pt the sidebar folds away; below 760 the inspector does too.
    /// At launch, and then only when the width crosses those lines, so a
    /// sidebar you open in a narrow window stays open. Folding never changes
    /// the stored inspector choice.
    private func fold(toWidth width: CGFloat) {
        let first = lastWidth == 0
        defer { lastWidth = width }
        if width < 980, first || lastWidth >= 980, columnVisibility != .detailOnly {
            columnVisibility = .detailOnly
            sidebarFoldedByWidth = true
        } else if width >= 980, !first, lastWidth < 980, sidebarFoldedByWidth {
            columnVisibility = .all
            sidebarFoldedByWidth = false
        }
        if width < 760, first || lastWidth >= 760 {
            inspectorFolded = true
        } else if width >= 760, inspectorFolded, first || lastWidth < 760 {
            inspectorFolded = false
        }
    }

    private func showInspectorNow() {
        withAnimation(.easeOut(duration: 0.2)) {
            showInspector = true
            inspectorFolded = false
        }
    }

    private func toggleInspector() {
        if inspectorShown {
            withAnimation(.easeOut(duration: 0.2)) { showInspector = false }
        } else {
            showInspectorNow()
        }
    }

    // MARK: - Commands

    /// Menu commands arrive as notifications; each is handled here.
    private func handlingCommands(_ content: some View) -> some View {
        handlingIconCommands(content)
        .onReceive(NotificationCenter.default.publisher(for: .revealSelectedIcon)) { _ in
            if let item = store.selectedItem { store.reveal(item) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .copySelectedIconPath)) { _ in
            if let item = store.selectedItem { store.copyPath(item) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .exportSelectedIcon)) { _ in
            Task { await store.exportSelected() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleAppearance)) { _ in
            // Default → Dark → Mono for an Icon Composer icon; Default ↔ Dark
            // for any other icon, which has no Mono.
            // Reads the saved state, not this view's colorScheme: two presses
            // can land before the view redraws (holding Space repeats), and the
            // second must see what the first did.
            LookSwitcher.advance(
                isDark: LookSwitcher.isDarkNow,
                hasMono: store.selectedItem?.hasComposerDocument == true
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .undoLastAction)) { _ in
            Task { await store.undo() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .suggestSelectedName)) { _ in
            Task { await store.suggestNameForSelected() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .renameSelectedWithAI)) { _ in
            Task { await store.renameSelectedWithAI() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .nameLibraryWithAI)) { _ in
            if store.isNamingLibrary {
                store.stopLibraryNaming()
            } else {
                namingPlan = store.libraryNamingPlan()
                isConfirmingLibraryNaming = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .trashSelectedIcon)) { _ in
            if let item = store.selectedItem, store.selectedIDs.count <= 1 {
                store.requestTrash(item)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showShortcuts)) { _ in
            store.isShowingShortcuts.toggle()
        }
        .onReceive(NotificationCenter.default.publisher(for: .showWhatsNew)) { _ in
            whatsNew = WhatsNew.notes(for: WhatsNew.currentVersion)
        }
        .onReceive(NotificationCenter.default.publisher(for: .copySelectedColors)) { _ in
            if let item = store.selectedItem { store.copyColors(of: item) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) { _ in
            // The search field lives in the sidebar, so a folded sidebar opens first.
            if columnVisibility == .detailOnly {
                withAnimation { columnVisibility = .all }
                sidebarFoldedByWidth = false
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(columnVisibility == .all ? 0 : 250))
                isSearchFocused = true
            }
        }
    }

    /// The Icon menu and window commands; split off so each chain stays small
    /// enough for the type checker.
    private func handlingIconCommands(_ content: some View) -> some View {
        content
        .onReceive(NotificationCenter.default.publisher(for: .saveSelectedCrop)) { _ in
            guard store.selectedItem != nil else { return }
            if inspectorShown {
                NotificationCenter.default.post(name: .inspectorSave, object: nil)
            } else {
                Task { await store.saveSelectedCrop() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .editName)) { _ in
            // The name field is in the inspector, so a hidden one opens first.
            let wasHidden = !inspectorShown
            if wasHidden { showInspectorNow() }
            Task { @MainActor in
                if wasHidden { try? await Task.sleep(for: .milliseconds(300)) }
                NotificationCenter.default.post(name: .focusNameField, object: nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .resetSelectedCrop)) { _ in
            store.resetSelectedCrop()
        }
        .onReceive(NotificationCenter.default.publisher(for: .startOverFromOriginal)) { _ in
            store.startOverFromImportedOriginal()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openInIconComposer)) { _ in
            guard let item = store.selectedItem else { return }
            Task { await store.openInIconComposer(item) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleInspector)) { _ in
            toggleInspector()
        }
        .onReceive(NotificationCenter.default.publisher(for: .newCollection)) { note in
            // With icon ids: a new collection holding them. Without: an empty
            // one, opened in the sidebar.
            // Made only once it is named, so Cancel leaves nothing behind and
            // ⌘Z undoes the whole collection.
            newCollectionIDs = note.object as? [String] ?? []
            newCollectionName = store.uniqueCollectionName("New Collection")
            isNamingNewCollection = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .renameCurrentCollection)) { _ in
            renaming = store.currentCollection
        }
    }

    private func namingMessage(for plan: LibraryNamingPlan) -> String {
        // Measured on the 700-icon library: 9½ minutes, ~0.8 s an icon including
        // moving files and saving metadata after every rename.
        let minutes = max(1, Int((Double(plan.toDescribe) * 0.9 / 60).rounded()))
        let time = plan.toDescribe == 0 ? "A few seconds" : "About \(minutes) min"
        let shown = plan.renameNames.prefix(12).joined(separator: ", ")
        let more = plan.renameNames.count > 12 ? " and \(plan.renameNames.count - 12) more" : ""
        let renamed = plan.toRename == 0
            ? "No icon has a machine-made name (Img 1044, mj var3…), so none is renamed."
            : "\(plan.toRename) icons with machine-made names get renamed after what they show: \(shown)\(more)."
        return """
        \(renamed)

        The other \(plan.toKeep) keep their names — ones you chose, and ones Apple Intelligence already named — and become searchable by what they show.

        \(time). You can keep working, stop it from the Icon menu, and ⌘Z puts every name back. Old names stay searchable.
        """
    }
}
