import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct IconGridView: View {
    @EnvironmentObject private var store: IconLibraryStore
    @AppStorage("gridIconSize") private var preferredIconSize = IconGridMetrics.defaultSize
    @State private var isDropTargeted = false
    @State private var isImporterPresented = false
    @State private var press = TilePress()

    var body: some View {
        GeometryReader { proxy in
            let metrics = layoutMetrics(for: proxy.size.width)
            let columns = [
                GridItem(.adaptive(minimum: metrics.iconSize, maximum: metrics.iconSize), spacing: metrics.spacing)
            ]

            ZStack {
                ScrollViewReader { scroller in
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: metrics.spacing) {
                            ForEach(store.visibleItems) { item in
                                IconTileView(item: item, isSelected: store.selectedIDs.contains(item.id), size: metrics.iconSize)
                                    // Where the tile is, so a press can be matched
                                    // to it (see TilePress).
                                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                                        press.frames[item.id] = $0
                                    }
                                    .onDisappear { press.frames[item.id] = nil }
                                    .accessibilityAction { store.select(item) }
                                    // Onto a collection in the sidebar. Starting on a
                                    // selected icon carries the whole selection.
                                    .draggable(IconDrag(iconIDs: dragIDs(for: item))) {
                                        IconDragPreview(item: item, count: dragIDs(for: item).count)
                                    }
                                    .contextMenu { tileMenu(for: item) }
                                    .accessibilityAddTraits(store.selectedIDs.contains(item.id) ? [.isSelected, .isButton] : [.isButton])
                                    .help(item.displayName)
                                    .id(item.id)
                            }
                        }
                        .padding(metrics.padding)
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                        press.viewport = $0
                    }
                    // Keeps the selection in view when the arrow keys move it.
                    .onChange(of: store.selectedID) { _, id in
                        if let id { scroller.scrollTo(id) }
                    }
                }
                .onChange(of: metrics.columnCount, initial: true) { _, count in
                    store.gridColumnCount = count
                }

                if isDropTargeted {
                    DropOverlayView()
                        .transition(.opacity)
                } else if store.visibleItems.isEmpty, let empty = emptyMessage {
                    ContentUnavailableView(empty.title, systemImage: empty.symbol, description: Text(empty.text))
                } else if store.visibleItems.isEmpty {
                    ContentUnavailableView {
                        Label("No Icons", systemImage: "photo")
                    } description: {
                        Text("Drop images here or import a batch.")
                    } actions: {
                        Button {
                            isImporterPresented = true
                        } label: {
                            Label("Import Images", systemImage: "square.and.arrow.down")
                        }
                    }
                }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDrop)
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.png, .jpeg, .webP, .heic, .tiff],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                Task { await store.importImages(from: urls) }
            }
        }
        .onAppear {
            press.start { id, modifiers in
                guard let item = store.visibleItems.first(where: { $0.id == id }) else { return }
                // Hand the keyboard back to the grid, so the arrows move
                // between icons after a search.
                NSApp.keyWindow?.makeFirstResponder(nil)
                store.select(item, modifiers: modifiers)
            } isPartOfSelection: { id in
                store.selectedIDs.count > 1 && store.selectedIDs.contains(id)
            } isBlocked: {
                store.isShowingShortcuts
            }
        }
        .onDisappear { press.stop() }
        .onReceive(NotificationCenter.default.publisher(for: .importImages)) { _ in
            isImporterPresented = true
        }
    }

    /// Why the grid is empty, when it is not simply an empty library.
    private var emptyMessage: (title: String, symbol: String, text: String)? {
        if !store.searchText.isEmpty {
            return ("No Results", "magnifyingglass", "Nothing matches \u{201C}\(store.searchText)\u{201D}. Search looks at names, old names and what an icon shows.")
        }
        if store.colorQuery != nil {
            return ("No Icons in This Colour", "drop", "Drag the colour slider, or press Esc to clear it.")
        }
        if store.currentCollection != nil {
            return ("Empty Collection", "folder", "Drag icons onto it in the sidebar, or choose Icon › Add to Collection.")
        }
        if store.selection == .used, !store.items.isEmpty {
            return ("No Used Icons", "checkmark.circle", "Mark an icon used from the inspector.")
        }
        return nil
    }

    /// The icons a drag starting on this icon carries.
    private func dragIDs(for item: IconItem) -> [String] {
        store.selectedIDs.contains(item.id) ? store.orderedSelectedIDs : [item.id]
    }

    /// Right-click acts on the selection when the icon is part of it, else on
    /// that icon alone (selecting it first, as Finder does).
    @ViewBuilder
    private func tileMenu(for item: IconItem) -> some View {
        let ids = dragIDs(for: item)
        let selectFirst = { if !store.selectedIDs.contains(item.id) { store.select(item) } }
        Menu("Add to Collection") {
            ForEach(store.collections) { collection in
                Button(collection.name) { store.addIcons(ids, to: collection.id) }
                    .disabled(store.selection == .collection(collection.id))
            }
            if !store.collections.isEmpty { Divider() }
            Button("New Collection with \(ids.count == 1 ? "Icon" : "\(ids.count) Icons")…") {
                NotificationCenter.default.post(name: .newCollection, object: ids)
            }
        }
        if let collection = store.currentCollection {
            Button("Remove from \u{201C}\(collection.name)\u{201D}") {
                store.removeIcons(ids, from: collection.id)
            }
        }
        Divider()
        Button("Open in Icon Composer") {
            selectFirst()
            NotificationCenter.default.post(name: .openInIconComposer, object: nil)
        }
        .disabled(!IconComposerService.isAvailable || ids.count > 1)
        Button("Export Icon Set…") {
            selectFirst()
            NotificationCenter.default.post(name: .exportSelectedIcon, object: nil)
        }
        .disabled(ids.count > 1)
        Button(item.isUsed ? "Mark Active" : "Mark Used") {
            selectFirst()
            Task { await store.toggleUsed(item) }
        }
        .disabled(ids.count > 1)
        Button("Show in Finder") { store.reveal(item) }
        Button("Copy") {
            selectFirst()
            store.copySelectedIcons()
        }
        Divider()
        Button("Move to Trash", role: .destructive) {
            selectFirst()
            Task { await store.moveIconToTrash(item) }
        }
        .disabled(ids.count > 1)
    }

    private func layoutMetrics(for width: CGFloat) -> GridLayoutMetrics {
        let compactWidth = width < 520
        let padding = compactWidth ? 12.0 : 20.0
        let availableWidth = max(IconGridMetrics.minimumSize, width - padding * 2)
        let iconSize = min(max(preferredIconSize, IconGridMetrics.minimumSize), min(IconGridMetrics.maximumSize, availableWidth))
        let spacing = min(22.0, max(10.0, iconSize * 0.16))
        // The same sum the adaptive grid does to fit its columns.
        let columnCount = max(1, Int((availableWidth + spacing) / (iconSize + spacing)))
        return GridLayoutMetrics(iconSize: iconSize, spacing: spacing, padding: padding, columnCount: columnCount)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }

        guard !fileProviders.isEmpty else {
            return false
        }

        let collector = DropURLCollector()
        let group = DispatchGroup()

        for provider in fileProviders {
            group.enter()
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                defer { group.leave() }
                if let data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    collector.append(url)
                }
            }
        }

        group.notify(queue: .main) {
            Task { await store.importImages(from: collector.urls) }
        }

        return true
    }
}

private struct GridLayoutMetrics {
    let iconSize: CGFloat
    let spacing: CGFloat
    let padding: CGFloat
    let columnCount: Int
}

private final class DropURLCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [URL] = []

    var urls: [URL] {
        lock.withLock { storage }
    }

    func append(_ url: URL) {
        lock.withLock {
            storage.append(url)
        }
    }
}

private struct DropOverlayView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(.regularMaterial)
            .overlay {
                VStack(spacing: 10) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 34, weight: .medium))
                    Text("Drop images to import")
                        .font(.headline)
                    Text("Multiple files are supported.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(.quaternary, lineWidth: 1)
            }
            .padding(28)
    }
}

/// Selects a tile on mouse-down, as Finder does, instead of on release like a
/// button. It watches the press at the window level and lets the event go on,
/// so SwiftUI still starts a drag from the same press — a gesture on the tile
/// would take the mouse and no drag could begin. Pressing an icon that is part
/// of a multiple selection waits for the release instead, so the whole
/// selection can be dragged onto a collection.
@MainActor
final class TilePress {
    /// Tile frames in the window's SwiftUI (global) space, by icon id.
    var frames: [String: CGRect] = [:]
    /// The grid's visible area; presses outside it (toolbar, sidebar,
    /// inspector) are not about tiles.
    var viewport: CGRect = .zero
    private var monitor: Any?
    private var waiting: (id: String, at: NSPoint)?

    func start(
        select: @escaping (String, NSEvent.ModifierFlags) -> Void,
        isPartOfSelection: @escaping (String) -> Bool,
        isBlocked: @escaping () -> Bool
    ) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
            guard let self, let window = event.window, window === NSApp.mainWindow,
                  window.attachedSheet == nil, let content = window.contentView else { return event }
            var point = content.convert(event.locationInWindow, from: nil)
            if !content.isFlipped { point.y = content.bounds.height - point.y }

            if event.type == .leftMouseUp {
                if let waiting = self.waiting,
                   hypot(event.locationInWindow.x - waiting.at.x, event.locationInWindow.y - waiting.at.y) < 4 {
                    select(waiting.id, [])
                }
                self.waiting = nil
                return event
            }

            // Tiles scrolled under the toolbar are not what a toolbar click is
            // about, and nothing under the shortcut card is either. A
            // Control-click is a right-click: the context menu handles it, and
            // eats the mouse-up a waiting press would need.
            guard !event.modifierFlags.contains(.control),
                  window.contentLayoutRect.contains(event.locationInWindow), !isBlocked(),
                  self.viewport.contains(point),
                  let id = self.frames.first(where: { $0.value.contains(point) })?.key else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .shift])
            if modifiers.isEmpty, isPartOfSelection(id) {
                self.waiting = (id, event.locationInWindow)
            } else {
                select(id, modifiers)
            }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
