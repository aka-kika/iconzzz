import SwiftUI
import UniformTypeIdentifiers

/// The sidebar: the library's three views, the collections, and the colour
/// slider at the bottom. A standard source list; macOS draws it.
struct LibrarySidebar: View {
    @EnvironmentObject private var store: IconLibraryStore
    /// Set to start renaming a collection (from a new collection, or its menu).
    @Binding var renaming: IconCollection?
    /// The collection a drag of icons is over right now.
    @State private var dropTargetID: String?
    @State private var isNewCollectionTargeted = false

    /// In the order ⌘1, ⌘2, ⌘3 pick them.
    private let libraryRows: [(filter: LibraryFilter, title: String, symbol: String)] = [
        (.active, "Active", "square.grid.2x2"),
        (.all, "All Icons", "square.stack"),
        (.used, "Used", "checkmark.circle"),
    ]

    var body: some View {
        // No List selection: the system paints a focused sidebar's selection
        // in the full accent, a large fourth accent mark whenever the sidebar
        // is clicked. Rows draw their own, as the Ops Manual's sidebar does:
        // the theme's soft selection mix, focused or not.
        List {
            Section {
                ForEach(libraryRows, id: \.filter) { row in
                    SidebarRowLabel(title: row.title, symbol: row.symbol, isSelected: store.selection == row.filter)
                        .badge(store.count(for: row.filter))
                        .sidebarPick(row.filter, store: store)
                        .listRowBackground(SelectionGround(isOn: store.selection == row.filter, isDropTarget: false))
                }
            } header: {
                SidebarSectionLabel("Library")
            }

            Section {
                ForEach(store.collections) { collection in
                    SidebarRowLabel(title: collection.name, symbol: "folder", isSelected: store.selection == .collection(collection.id))
                        .badge(store.count(for: .collection(collection.id)))
                        .sidebarPick(.collection(collection.id), store: store)
                        // The row a drag is over lights up in the accent.
                        .listRowBackground(SelectionGround(
                            isOn: store.selection == .collection(collection.id),
                            isDropTarget: dropTargetID == collection.id
                        ))
                        // Icons dragged from the grid arrive as picture copies
                        // (what Finder needs); which icons they are is what the
                        // grid noted when the drag began.
                        .onDrop(of: IconDrag.dropTypes, isTargeted: Binding(
                            get: { dropTargetID == collection.id },
                            set: { over in
                                if over {
                                    dropTargetID = collection.id
                                } else if dropTargetID == collection.id {
                                    dropTargetID = nil
                                }
                            }
                        )) { _ in
                            dropTargetID = nil
                            guard let ids = store.takeGridDrag() else { return false }
                            store.addIcons(ids, to: collection.id)
                            return true
                        }
                        .accessibilityHint("Drop icons here to add them")
                        .contextMenu {
                            Button("Rename") { renaming = collection }
                            Divider()
                            Button("Delete Collection", role: .destructive) {
                                store.deleteCollection(collection.id)
                            }
                        }
                }
                .onMove { store.moveCollections(from: $0, to: $1) }

                if store.collections.isEmpty {
                    Text("No collections yet")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .help("Make one with New Collection below, then drag icons onto it.")
                        .selectionDisabled()
                }
            } header: {
                SidebarSectionLabel("Collections")
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                ColorBarView()
                // One plus for what the library can add: a collection or
                // images (Kika, 13 Dec: the title row's plus moved here).
                // Icons dropped on it start a new collection holding them.
                Menu {
                    Button("New Collection") {
                        NotificationCenter.default.post(name: .newCollection, object: nil)
                    }
                    Button("Import Images") {
                        NotificationCenter.default.post(name: .importImages, object: nil)
                    }
                } label: {
                    Image(systemName: "plus") // symbol.add
                        .font(.system(size: IconChrome.toggleSymbolSize, weight: .light))
                        .frame(width: IconChrome.buttonSize, height: IconChrome.buttonSize)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Add")
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(IconTheme.accent.opacity(isNewCollectionTargeted ? 0.22 : 0))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(IconTheme.accent.opacity(isNewCollectionTargeted ? 0.9 : 0), lineWidth: 1.5)
                        }
                }
                .padding(.horizontal, -6)
                .onDrop(of: IconDrag.dropTypes, isTargeted: $isNewCollectionTargeted) { _ in
                    isNewCollectionTargeted = false
                    guard let ids = store.takeGridDrag() else { return false }
                    NotificationCenter.default.post(name: .newCollection, object: ids)
                    return true
                }
                .help("New collection or import images. Drop icons here to make a collection with them.")
                .accessibilityHint("Drop icons here to make a collection with them")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }
}

/// A sidebar row by the manual: 12.5 pt text, a 14.5 pt light symbol.
private struct SidebarRowLabel: View {
    let title: String
    let symbol: String
    var isSelected = false

    var body: some View {
        Label {
            Text(title)
                .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                .foregroundStyle(isSelected ? IconTheme.link : IconTheme.text)
        } icon: {
            // In the ink, not the accent the sidebar gives its symbols by
            // default: six tinted symbols were most of the window's accent
            // (color-60-30-10 check, 2026-12-12).
            Image(systemName: symbol).font(.system(size: 14.5, weight: .light))
                .foregroundStyle(IconTheme.text)
        }
    }
}

/// A sidebar row's ground: the selection mix when it is the open view, the
/// accent with a ring while icons are dragged over it, nothing otherwise.
private struct SelectionGround: View {
    let isOn: Bool
    let isDropTarget: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(isDropTarget ? IconTheme.accent.opacity(0.22) : isOn ? IconTheme.selection : .clear)
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(IconTheme.accent.opacity(isDropTarget ? 0.9 : 0), lineWidth: 1.5)
            }
            .padding(.horizontal, 10)
    }
}

private extension View {
    /// A click opens the row's view; VoiceOver hears it as a button that is
    /// selected when open.
    func sidebarPick(_ filter: LibraryFilter, store: IconLibraryStore) -> some View {
        self
            .contentShape(Rectangle())
            .onTapGesture { store.selection = filter }
            .accessibilityAddTraits(store.selection == filter ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { store.selection = filter }
    }
}

/// A section's label: 10.5 pt semibold capitals.
private struct SidebarSectionLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityLabel(title)
    }
}

/// One dragged icon (a drag starting on a selected icon carries the whole
/// selection, one of these each). Inside the app it is the icon's id, for a
/// collection; dropped anywhere else (Finder, the Desktop, a chat) it is a
/// copy of its 1024 picture under its name, as in Photka (Kika, 13 Dec). The
/// library does not change.
struct IconDrag: Codable, Transferable, Identifiable {
    let iconID: String
    var id: String { iconID }
    let fileURL: URL
    let name: String

    /// What a sidebar drop target listens for.
    static let dropTypes: [UTType] = [.png, .fileURL, .json]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { SentTransferredFile($0.fileURL, allowAccessingOriginalFile: false) }
            // The system adds the type's extension itself.
            .suggestedFileName { $0.name }
        CodableRepresentation(contentType: .json)
    }
}

/// The picture under the pointer while dragging icons: up to three in a
/// small pile, and how many when there are more than one.
struct IconDragPreview: View {
    let items: [IconItem]

    var body: some View {
        let shown = Array(items.prefix(3))
        ZStack(alignment: .topLeading) {
            ForEach(Array(shown.enumerated().reversed()), id: \.element.id) { index, item in
                LocalFileImage(url: item.gridImageURL(pixels: 128, isDark: false), revision: item.imageRevision)
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .clipShape(TileShape())
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                    .offset(x: CGFloat(index) * 6, y: CGFloat(index) * 6)
            }
        }
        .frame(width: 64 + CGFloat(shown.count - 1) * 6, height: 64 + CGFloat(shown.count - 1) * 6, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if items.count > 1 {
                Text("\(items.count)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(IconTheme.onAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(IconTheme.link))
                    .offset(x: 8, y: -8)
            }
        }
        .padding(10)
    }
}
