import SwiftUI

/// The window: a sidebar (library, collections, colour), the grid under its
/// title row, and a hideable inspector. No title bar: the title, the count,
/// Import, the look switch and the two panel buttons sit on the traffic
/// lights' row, as in Kika's Ops Manual and reshelf.
struct ContentView: View {
    @EnvironmentObject private var store: IconLibraryStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var isConfirmingLibraryNaming = false
    @State private var namingPlan: LibraryNamingPlan?
    /// Icons the Tag Library question is about; non-nil while it shows.
    @State private var tagLibraryCount: Int?
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @AppStorage("showInspector") private var showInspector = true
    /// The inspector's width, dragged at its left edge (260 to 560).
    @AppStorage("inspectorWidth") private var inspectorWidth = 300.0
    @State private var isResizingInspector = false
    @AppStorage(LookSwitcher.monoKey) private var isMono = false
    @AppStorage("gridIconSize") private var gridIconSize = IconGridMetrics.defaultSize
    @FocusState private var isSearchFocused: Bool
    @State private var renaming: IconCollection?
    @State private var renameText = ""
    /// A new collection waits for its name: Cancel makes none.
    @State private var isNamingNewCollection = false
    @State private var newCollectionIDs: [String] = []
    @State private var newCollectionName = ""
    /// Icons waiting for a tag from Add Tag….
    @State private var tagIDs: [String] = []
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
            .modifier(TagLibraryQuestion(count: $tagLibraryCount))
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
            .modifier(AddTagPrompt(ids: $tagIDs))
            // The library folder from Settings is gone: an unplugged drive or a
            // moved folder. Nothing is set up in its place.
            .alert("Library folder not found", isPresented: $store.isShowingMissingLibrary) {
                Button("Try Again") { Task { await store.retryMissingLibrary() } }
                Button("Choose Folder…") { LibraryLocation.chooseNewLocation(current: store.rootURL) }
                Button("Not Now", role: .cancel) { }
            } message: {
                Text("iconzzz can't find the library at \(store.rootURL.path). If it is on a drive, connect it and try again. Nothing was changed.")
            }
            // On views of their own, so "Do not ask again" stays on the trash
            // question and never shows in the other alerts.
            .background {
                Color.clear
                    .trashQuestion(store: store, isShown: !store.trashQuestionAlwaysAsks)
                    .dialogSuppressionToggle(isSuppressed: trashQuestionSuppressed)
                Color.clear
                    .trashQuestion(store: store, isShown: store.trashQuestionAlwaysAsks)
            }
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
                if store.isShowingLargeEditor {
                    LargeCropEditor(draft: store.draft)
                        .transition(.opacity)
                }
            }
            .animation(panelAnimation, value: store.isShowingLargeEditor)
            .overlay {
                if store.isShowingShortcuts {
                    ShortcutsOverlay()
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: store.isShowingShortcuts ? 0.12 : 0.22), value: store.isShowingShortcuts)
            // What the app just did shows in the subtitle for a few seconds,
            // then the subtitle goes back to the count.
            .task(id: store.statusText) {
                let shown = store.statusText
                guard !shown.isEmpty else { return }
                try? await Task.sleep(for: .seconds(5))
                if store.statusText == shown, store.libraryNaming == nil, store.libraryTagging == nil, !Self.isProblem(shown) {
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
                } else if phase == .active {
                    // A file restored, synced or edited while the app was in
                    // the back is read in before anything can be saved over it.
                    Task { await store.reloadIfChangedOutside() }
                }
            }
    }

    private var library: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            LibrarySidebar(renaming: $renaming)
                // The window's own toggle stands at 110.5 (below), not the system's.
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 320)
                // Linen & Ink's sidebar: the ink over the paper at 0.04.
                .background(IconTheme.sidebar.ignoresSafeArea())
                .scrollContentBackground(.hidden)
        } detail: {
            detailColumns
        }
        .navigationTitle(title)
        // In the sidebar: a search field in the title row would fold away with it.
        .searchable(text: $store.searchText, placement: .sidebar, prompt: "Name, tag or what it shows")
        .searchFocused($isSearchFocused)
        .background(MainWindowChromeConfigurator())
        .overlay { windowToggles }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { fold(toWidth: $0) }
    }

    /// The grid and, beside it, the inspector as a plain column with its own
    /// drag handle, as in reshelf. Not SwiftUI's `.inspector`: that makes the
    /// inspector a split-view column too, and on a Retina screen AppKit's split
    /// view then kept re-reading the columns' smallest sizes until it stopped
    /// the app ("more Update Constraints in Window passes than there are
    /// views"): at launch with a window under about 980 pt, and when a narrow
    /// window was made wide again. The split view now holds only the sidebar.
    private var detailColumns: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                gridHeader
                IconGridView()
            }
            // 200 + 120 + 8 + 260 stays under the window's 640 minimum.
            .frame(minWidth: 120, maxWidth: .infinity, maxHeight: .infinity)
            // Icons never sit on the warm paper: a plain neutral grey, so their
            // own colours are not tinted.
            .background(IconTheme.iconGround.ignoresSafeArea())

            if inspectorShown {
                ResizeDivider(
                    width: Binding(get: { CGFloat(inspectorWidth) }, set: { inspectorWidth = Double($0) }),
                    isDragging: $isResizingInspector,
                    minWidth: 260,
                    // Up to 560 for a big preview, for exact cropping (Kika, 13 Dec).
                    maxWidth: 560
                )
                .frame(width: 8)
                .frame(maxHeight: .infinity)
                .accessibilityLabel("Inspector width")
                // From the window's top: its title row holds the icon's name,
                // level with the grid's title.
                InspectorView(draft: store.draft)
                    .frame(width: shownInspectorWidth)
                    .frame(maxHeight: .infinity)
                    .clipped()
                    .transition(.move(edge: .trailing))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .titleBarColumn()
    }

    /// The dragged width, but never so wide that the grid gets less than its
    /// 120 pt (the sidebar counted at its widest, 320).
    private var shownInspectorWidth: CGFloat {
        let room = lastWidth - (sidebarShown ? 320 : 0) - 120 - 8
        return max(260, min(CGFloat(inspectorWidth), lastWidth > 0 ? room : 560))
    }

    // MARK: - Window top

    private var sidebarShown: Bool { columnVisibility != .detailOnly }

    /// The grid's title row: the title and the count under it, nothing else
    /// (Kika, 13 Dec): Import moved to the sidebar's plus menu, the look to a
    /// symbol beside the sidebar toggle.
    private var gridHeader: some View {
        ColumnHeader(
            title: title,
            subtitle: subtitle,
            leadingInset: sidebarShown ? IconChrome.columnPadding : IconChrome.headerInsetWithoutSidebar,
            trailingInset: inspectorShown ? IconChrome.columnPadding - 4 : IconChrome.inspectorToggleRoom + IconChrome.columnPadding
        ) {
            EmptyView()
        }
    }

    /// The sidebar and inspector buttons belong to the window, not a column:
    /// on the traffic lights' line, so they stay put when their panel closes
    /// (Design Ops Manual, Sidebar and Inspector).
    private var windowToggles: some View {
        GeometryReader { geometry in
            ChromeButton(systemImage: "sidebar.left", label: sidebarShown ? "Hide Sidebar" : "Show Sidebar", help: "Show or hide the sidebar (⌃⌘S)") {
                toggleSidebar()
            }
            .position(IconChrome.sidebarToggleCenter)
            LookButton(look: lookBinding, hasMono: store.selectedItem?.hasComposerDocument == true)
                .position(IconChrome.lookButtonCenter)
            ChromeButton(systemImage: "sidebar.right", label: inspectorShown ? "Hide Inspector" : "Show Inspector", help: "Show or hide the inspector (⌥⌘I)") {
                toggleInspector()
            }
            .position(x: geometry.size.width - IconChrome.inspectorToggleFromRight, y: IconChrome.sidebarToggleCenter.y)
        }
        .ignoresSafeArea()
    }

    private func toggleSidebar() {
        withAnimation(panelAnimation) {
            columnVisibility = sidebarShown ? .detailOnly : .all
        }
        sidebarFoldedByWidth = false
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
        if let progress = store.libraryTagging {
            return "Tagging \(progress.done) of \(progress.total)"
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
        if case .precise = store.colorQuery {
            text += " · exact colour"
        } else if store.colorQuery != nil {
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

    /// The panel's slide (`motion.panel` 0.2); with Reduce Motion on it
    /// changes at once.
    private var panelAnimation: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeOut(duration: 0.2)
    }

    private func showInspectorNow() {
        withAnimation(panelAnimation) {
            showInspector = true
            inspectorFolded = false
        }
    }

    private func toggleInspector() {
        if inspectorShown {
            withAnimation(panelAnimation) { showInspector = false }
        } else {
            showInspectorNow()
        }
    }

    // MARK: - Commands

    /// Menu commands arrive as notifications; each is handled here.
    private func handlingCommands(_ content: some View) -> some View {
        handlingIconCommands(content)
        .onReceive(NotificationCenter.default.publisher(for: .addTag)) { note in
            tagIDs = (note.object as? [String]) ?? store.actionItems.map(\.id)
        }
        .onReceive(NotificationCenter.default.publisher(for: .revealSelectedIcon)) { _ in
            store.reveal(store.actionItems)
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
        .onReceive(NotificationCenter.default.publisher(for: .removeBackground)) { _ in
            Task { await store.removeBackgroundFromSelected() }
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
        .onReceive(NotificationCenter.default.publisher(for: .tagLibraryWithAI)) { _ in
            if store.isTaggingLibrary {
                store.stopLibraryTagging()
            } else if store.canAskToTagLibrary {
                tagLibraryCount = store.untaggedCount
            } else {
                store.startLibraryTagging() // says why it cannot run
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .nameLibraryWithAI)) { _ in
            if store.isNamingLibrary {
                store.stopLibraryNaming()
            } else {
                namingPlan = store.libraryNamingPlan()
                isConfirmingLibraryNaming = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .trashSelectedIcon)) { note in
            // The plain Delete key sends `true`: it always asks first.
            store.requestTrash(store.actionItems, alwaysAsk: note.object as? Bool ?? false)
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
            // The search field lives in the sidebar, so a folded sidebar opens
            // first, and focus waits until the field has slid in (read before
            // opening: after it the visibility already says .all).
            let wasFolded = columnVisibility == .detailOnly
            if wasFolded {
                withAnimation { columnVisibility = .all }
                sidebarFoldedByWidth = false
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(wasFolded ? 250 : 0))
                isSearchFocused = true
            }
        }
    }

    /// The Icon menu and window commands; split off so each chain stays small
    /// enough for the type checker.
    private func handlingIconCommands(_ content: some View) -> some View {
        content
        .onReceive(NotificationCenter.default.publisher(for: .saveSelectedCrop)) { _ in
            guard store.selectedItem != nil, store.selectedIDs.count <= 1 else { return }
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

/// "Tag the library with Apple Intelligence?": how many, what stays, how
/// long. Asked before a run that can take an hour, as Name Library asks.
private struct TagLibraryQuestion: ViewModifier {
    @EnvironmentObject private var store: IconLibraryStore
    @Binding var count: Int?

    func body(content: Content) -> some View {
        content.alert(
            "Tag the library with Apple Intelligence?",
            isPresented: Binding(get: { count != nil }, set: { if !$0 { count = nil } }),
            presenting: count
        ) { _ in
            Button("Tag Library") { store.startLibraryTagging() }
            Button("Cancel", role: .cancel) {}
        } message: { count in
            Text("""
            \(count == 1 ? "1 icon has" : "\(count) icons have") no tags from Apple Intelligence yet. Each gets words for what it shows, its mood or style, and its shape. Your own tags, and the ones you took off, stay as they are.

            \(IconLibraryStore.taggingEstimate(for: count)), about 5 seconds an icon. You can keep working, stop it from the Icon menu and run it again to carry on, and ⌘Z takes the run's tags off.
            """)
        }
    }
}

private extension View {
    /// "Move to the Trash?" for one icon or many.
    func trashQuestion(store: IconLibraryStore, isShown: Bool) -> some View {
        confirmationDialog(
            store.trashConfirmationTitle,
            isPresented: Binding(
                get: { isShown && !store.trashCandidates.isEmpty },
                set: { if !$0 { store.trashCandidates = [] } }
            ),
            presenting: store.trashCandidates
        ) { items in
            // Return confirms, Esc cancels (Kika, 13 Dec): a destructive
            // button is not the default on its own. It is the Trash, so
            // ⌘Z or Put Back brings the icons back.
            Button(items.count == 1 ? "Move to Trash" : "Move \(items.count) Icons to Trash", role: .destructive) {
                Task { await store.moveIconsToTrash(items) }
            }
            .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) { }
                .keyboardShortcut(.cancelAction)
        } message: { _ in
            Text(store.trashConfirmationMessage)
        }
    }
}


/// Add Tag… for one icon or a selection: asks for the tag, adds it to all.
private struct AddTagPrompt: ViewModifier {
    @EnvironmentObject private var store: IconLibraryStore
    @Binding var ids: [String]
    @State private var text = ""

    func body(content: Content) -> some View {
        content.alert(
            ids.count > 1 ? "Add a Tag to \(ids.count) Icons" : "Add a Tag",
            isPresented: Binding(get: { !ids.isEmpty }, set: { if !$0 { ids = [] } })
        ) {
            TextField("Tag", text: $text)
            Button("Add") {
                store.addTag(text, to: ids)
                text = ""
            }
            Button("Cancel", role: .cancel) { text = "" }
        } message: {
            Text("Commas add several. Search finds the icons by it.")
        }
    }
}
