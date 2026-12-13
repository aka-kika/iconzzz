import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct IconGridView: View {
    @EnvironmentObject private var store: IconLibraryStore
    @AppStorage("gridIconSize") private var preferredIconSize = IconGridMetrics.defaultSize
    @State private var isDropTargeted = false
    @State private var isImporterPresented = false
    @State private var press = TilePress()
    /// The box being drawn over empty space to select many icons.
    @State private var marquee: Marquee?
    /// Where the grid is scrolled to, and how tall its content and its
    /// window onto it are; the box scrolls the grid near the edges.
    @State private var scrollPosition = ScrollPosition(idType: String.self)
    /// Only the visible height is view state: it sets the content's least
    /// height and changes only with the window. The scroll offset and the
    /// content height change on every scroll frame; kept as view state they
    /// redrew every visible tile on each frame (0.9.0: scrolling cost about
    /// three times the CPU of 0.8.3). They live in a holder SwiftUI does not
    /// watch, read only while a box is being drawn.
    @State private var viewportHeight: CGFloat = 0
    @State private var scrollGeometry = GridScrollGeometry()
    @State private var autoScroll: Task<Void, Never>?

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
                                IconTileView(item: item, isSelected: store.selectedIDs.contains(item.id), size: metrics.iconSize, isNaming: store.namingIDs.contains(item.id))
                                    // Where the tile is, so a press can be matched
                                    // to it (see TilePress).
                                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                                        press.frames[item.id] = $0
                                    }
                                    // Where it sits in the grid's content, which
                                    // scrolling does not change: what a box
                                    // drawn over the grid is matched against.
                                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.contentSpace)) } action: {
                                        press.contentFrames[item.id] = $0
                                    }
                                    .onDisappear { press.frames[item.id] = nil }
                                    .accessibilityAction { store.select(item) }
                                    .accessibilityAction(named: store.selectedIDs.contains(item.id) ? "Remove from Selection" : "Add to Selection") {
                                        store.select(item, modifiers: .command)
                                    }
                                    // Onto a collection in the sidebar, or out of the
                                    // app as a copy of the picture. One of the grid's
                                    // drag container: a selected icon carries the
                                    // whole selection (see below).
                                    .draggable(containerItemID: item.id)
                                    .contextMenu { tileMenu(for: item) }
                                    .accessibilityAddTraits(store.selectedIDs.contains(item.id) ? [.isSelected, .isButton] : [.isButton])
                                    .help(item.displayName)
                                    .id(item.id)
                            }
                        }
                        // The drag payload is made when a drag starts, not per
                        // tile; an icon outside the selection goes alone.
                        .dragContainer(for: IconDrag.self) { ids in
                            store.gridDrag = (ids, Date())
                            let wanted = Set(ids)
                            let byID = Dictionary(store.visibleItems.lazy.filter { wanted.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                            return ids.compactMap { byID[$0] }.map {
                                IconDrag(iconID: $0.id, fileURL: $0.imageURL, name: $0.displayName)
                            }
                        }
                        .dragContainerSelection(store.orderedSelectedIDs)
                        .dragPreviewsFormation(.stack)
                        .padding(.horizontal, metrics.padding)
                        .padding(.bottom, metrics.padding)
                        // The title row above ends at 84 (Titles: content.top);
                        // 6 keeps the selection ring clear of the edge.
                        .padding(.top, 6)
                        // Down to the bottom of the window, so empty space under
                        // a short grid takes a click or a box too.
                        .frame(maxWidth: .infinity, minHeight: viewportHeight, alignment: .top)
                        .background {
                            Color.clear
                                .contentShape(Rectangle())
                                .gesture(marqueeGesture)
                                .onTapGesture { clickedEmptySpace() }
                                .accessibilityHidden(true)
                        }
                        .overlay(alignment: .topLeading) {
                            if let rect = marquee?.rect {
                                MarqueeBox()
                                    .frame(width: rect.width, height: rect.height)
                                    .offset(x: rect.minX, y: rect.minY)
                                    .allowsHitTesting(false)
                            }
                        }
                        .coordinateSpace(.named(Self.contentSpace))
                    }
                    .scrollPosition($scrollPosition)
                    .onScrollGeometryChange(for: GridScrollValues.self) { geometry in
                        GridScrollValues(
                            offset: geometry.contentOffset.y,
                            viewportHeight: geometry.containerSize.height,
                            contentHeight: geometry.contentSize.height
                        )
                    } action: { _, new in
                        scrollGeometry.value = new
                        if new.viewportHeight != viewportHeight {
                            viewportHeight = new.viewportHeight
                        }
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                        press.viewport = $0
                    }
                    // Keeps the selection in view when the arrow keys move it.
                    // Only when the tile is not fully in view: scrollTo makes the
                    // lazy grid walk its whole list (a fifth of each arrow
                    // press on 700 icons), and a tile in view needs nothing.
                    .onChange(of: store.selectedID) { _, id in
                        guard let id else { return }
                        if let frame = press.frames[id], press.viewport.contains(frame) { return }
                        scroller.scrollTo(id)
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
            return ("No Results", "magnifyingglass", "Nothing matches \u{201C}\(store.searchText)\u{201D}. Search looks at names, old names, tags and what an icon shows.")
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

    /// The same, as icons, the one under the pointer first.
    private func dragItems(for item: IconItem) -> [IconItem] {
        guard store.selectedIDs.contains(item.id) else { return [item] }
        return [item] + store.selectedItems.filter { $0.id != item.id }
    }

    // MARK: - Selecting many

    static let contentSpace = "iconGridContent"

    /// A click on empty space clears the selection, as in Finder. With ⌘ or
    /// ⇧ held it leaves the selection alone.
    private func clickedEmptySpace() {
        guard NSEvent.modifierFlags.intersection([.command, .shift]).isEmpty else { return }
        NSApp.keyWindow?.makeFirstResponder(nil)
        store.clearSelection()
    }

    /// A box dragged over empty space selects the icons it touches. ⇧ adds
    /// them to the selection, ⌘ flips them, as in Finder.
    private var marqueeGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.contentSpace))
            .onChanged { value in
                if marquee == nil {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    let flags = NSEvent.modifierFlags
                    let mode: Marquee.Mode = flags.contains(.command) ? .flip : (flags.contains(.shift) ? .add : .replace)
                    marquee = Marquee(start: value.startLocation, current: value.location, mode: mode,
                                      base: mode == .replace ? [] : store.selectedIDs)
                    startAutoScroll()
                }
                marquee?.current = value.location
                marquee?.pointerInViewport = value.location.y - scrollGeometry.value.offset
                applyMarquee()
            }
            .onEnded { _ in
                autoScroll?.cancel()
                autoScroll = nil
                marquee = nil
            }
    }

    private func applyMarquee() {
        guard let marquee else { return }
        let rect = marquee.rect
        let shown = Set(store.visibleItems.map(\.id))
        let hit = Set(press.contentFrames.compactMap { id, frame in
            shown.contains(id) && frame.intersects(rect) ? id : nil
        })
        let ids: Set<String> = switch marquee.mode {
        case .replace: hit
        case .add: marquee.base.union(hit)
        case .flip: marquee.base.symmetricDifference(hit)
        }
        if ids != store.selectedIDs || (ids.isEmpty && store.selectedID != nil) {
            store.setSelection(ids)
        }
    }

    /// While the box is held near the top or bottom edge, the grid scrolls
    /// and the box grows with it.
    private func startAutoScroll() {
        autoScroll?.cancel()
        autoScroll = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard var box = marquee else { return }
                let geometry = scrollGeometry.value
                let edge: CGFloat = 36
                let y = box.pointerInViewport
                var speed: CGFloat = 0
                if y < edge {
                    speed = -min(24, (edge - y) * 0.5)
                } else if y > geometry.viewportHeight - edge {
                    speed = min(24, (y - (geometry.viewportHeight - edge)) * 0.5)
                }
                let maxOffset = max(0, geometry.contentHeight - geometry.viewportHeight)
                let target = min(maxOffset, max(0, geometry.offset + speed))
                guard speed != 0, target != geometry.offset else { continue }
                scrollPosition.scrollTo(y: target)
                scrollGeometry.value.offset = target
                box.current.y = y + target
                marquee = box
                applyMarquee()
            }
        }
    }

    /// Right-click acts on the selection when the icon is part of it, else on
    /// that icon alone (selecting it first, as Finder does). In the manual's
    /// order: naming, collections, the icon's own actions, its files, and
    /// the one that takes it away alone at the end. Items that work on one
    /// icon only are greyed for many, never hidden.
    @ViewBuilder
    private func tileMenu(for item: IconItem) -> some View {
        // Kika, 13 Dec: Photka's row of icons on top, then short rows in
        // small groups, as narrow as Photka's ("slimmer like in photka"): one
        // Rename (the Apple Intelligence one lives in the inspector and the
        // Icon menu), in the Design Ops order (Rename; Show in Finder, Copy
        // Path, Export; Trash alone and last), no "..." on items. Built from
        // the items alone: no system call per tile (the 0.9.0 speed lesson).
        let ids = dragIDs(for: item)
        let items = dragItems(for: item)
        let many = ids.count > 1
        let allUsed = store.allUsed(items)
        let selectFirst = { if !store.selectedIDs.contains(item.id) { store.select(item) } }
        ControlGroup {
            Button {
                selectFirst()
                store.copySelectedIcons()
            } label: { Label { Text("Copy") } icon: { TileMenuSymbol.copy } }
            Button {
                IconSharing.share(items.map(\.imageURL))
            } label: { Label { Text("Share") } icon: { TileMenuSymbol.share } }
            Button {
                selectFirst()
                Task { await store.setUsed(items, to: !allUsed) }
            } label: {
                Label { Text(allUsed ? "Mark Active" : "Mark Used") } icon: { allUsed ? TileMenuSymbol.used : TileMenuSymbol.notUsed }
            }
        }
        .controlGroupStyle(.palette)
        // The window's tint must not reach these: with it Photka's icons
        // came out black on the dark menu.
        .tint(nil)

        Divider()

        Button("Rename") {
            selectFirst()
            NotificationCenter.default.post(name: .editName, object: nil)
        }
        .disabled(many)

        Divider()

        Button("Add Tag") {
            NotificationCenter.default.post(name: .addTag, object: ids)
        }
        Menu("Add to Collection") {
            ForEach(store.collections) { collection in
                Button(collection.name) { store.addIcons(ids, to: collection.id) }
                    .disabled(store.selection == .collection(collection.id))
            }
            if !store.collections.isEmpty { Divider() }
            Button("New Collection") {
                NotificationCenter.default.post(name: .newCollection, object: ids)
            }
        }
        if let collection = store.currentCollection {
            Button("Remove from \u{201C}\(collection.name)\u{201D}") {
                store.removeIcons(ids, from: collection.id)
            }
        }

        Divider()

        Button("Remove Background") {
            store.select(item)
            NotificationCenter.default.post(name: .removeBackground, object: nil)
        }
        .disabled(many || item.hasComposerDocument)
        Button("Open in Icon Composer") {
            selectFirst()
            NotificationCenter.default.post(name: .openInIconComposer, object: nil)
        }
        .disabled(!IconComposerService.isAvailable || many)

        Divider()

        Button("Show in Finder") { store.reveal(items) }
        Button("Copy Path") { store.copyPath(item) }
            .disabled(many)
        Button("Export") {
            selectFirst()
            NotificationCenter.default.post(name: .exportSelectedIcon, object: nil)
        }
        .disabled(many)

        Divider()

        Button(many ? "Move \(ids.count) Icons to Trash" : "Move to Trash", role: .destructive) {
            selectFirst()
            store.requestTrash(items)
        }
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
        // The grid's own icons dropped back on it: nothing to import.
        if store.takeGridDrag() != nil { return false }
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

/// A box drawn over the grid, in the grid content's own space.
private struct Marquee {
    enum Mode { case replace, add, flip }
    var start: CGPoint
    var current: CGPoint
    let mode: Mode
    /// The selection before the box, for ⇧ and ⌘.
    let base: Set<String>
    /// The pointer's height in the visible part of the grid.
    var pointerInViewport: CGFloat = 0

    var rect: CGRect {
        CGRect(x: min(start.x, current.x), y: min(start.y, current.y),
               width: abs(current.x - start.x), height: abs(current.y - start.y))
    }
}

private struct GridScrollValues: Equatable {
    var offset: CGFloat = 0
    var viewportHeight: CGFloat = 0
    var contentHeight: CGFloat = 0
}

/// Where the grid is scrolled to. A class, so writing it on every scroll
/// frame does not redraw the grid (see IconGridView.viewportHeight).
@MainActor
private final class GridScrollGeometry {
    var value = GridScrollValues()
}

/// The selection box: the accent, faint inside, a hairline around.
private struct MarqueeBox: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(IconTheme.accent.opacity(0.12))
            .overlay {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(IconTheme.accent.opacity(0.7), lineWidth: 1)
            }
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
    /// Tile frames in the grid content's own space, kept while a tile is
    /// scrolled away, so a box can reach tiles it scrolled past.
    var contentFrames: [String: CGRect] = [:]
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

/// The right-click menu's icon row, drawn once: each symbol centred on one
/// square, so the row spaces its icons evenly (Photka's MenuSymbol.even).
@MainActor
enum TileMenuSymbol {
    static let copy = even("doc.on.doc")
    static let share = even("square.and.arrow.up")
    static let notUsed = even("checkmark.circle")
    static let used = even("checkmark.circle.fill")

    private static func even(_ name: String) -> Image {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .light)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else {
            return Image(systemName: name)
        }
        let side: CGFloat = 20
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let s = symbol.size
            symbol.draw(in: NSRect(x: (rect.width - s.width) / 2, y: (rect.height - s.height) / 2, width: s.width, height: s.height))
            return true
        }
        image.isTemplate = true
        return Image(nsImage: image)
    }
}

/// The system share sheet for icon pictures, at the pointer (Photka's way).
@MainActor
enum IconSharing {
    static func share(_ urls: [URL]) {
        let here = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !here.isEmpty, let window = NSApp.mainWindow ?? NSApp.keyWindow, let view = window.contentView else { return }
        let picker = NSSharingServicePicker(items: here)
        let at = view.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        // From the right-click menu the menu is still closing: a picker shown
        // at once never appears (Photka, 10 Dec). A moment later it does.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            picker.show(relativeTo: NSRect(x: at.x, y: at.y, width: 1, height: 1), of: view, preferredEdge: .minY)
        }
    }
}
