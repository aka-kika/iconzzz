import SwiftUI
import UniformTypeIdentifiers

/// The sidebar: the library's three views, the collections, and the colour
/// slider at the bottom. A standard source list; macOS draws it.
struct LibrarySidebar: View {
    @EnvironmentObject private var store: IconLibraryStore
    /// Set to start renaming a collection (from a new collection, or its menu).
    @Binding var renaming: IconCollection?

    /// In the order ⌘1, ⌘2, ⌘3 pick them.
    private let libraryRows: [(filter: LibraryFilter, title: String, symbol: String)] = [
        (.active, "Active", "square.grid.2x2"),
        (.all, "All Icons", "square.stack"),
        (.used, "Used", "checkmark.circle"),
    ]

    var body: some View {
        List(selection: Binding(get: { store.selection }, set: { if let new = $0 { store.selection = new } })) {
            Section("Library") {
                ForEach(libraryRows, id: \.filter) { row in
                    Label(row.title, systemImage: row.symbol)
                        .badge(store.count(for: row.filter))
                        .tag(row.filter)
                }
            }

            Section("Collections") {
                ForEach(store.collections) { collection in
                    Label(collection.name, systemImage: "folder")
                        .badge(store.count(for: .collection(collection.id)))
                        .tag(LibraryFilter.collection(collection.id))
                        .dropDestination(for: IconDrag.self) { drags, _ in
                            let ids = drags.flatMap(\.iconIDs)
                            guard !ids.isEmpty else { return false }
                            store.addIcons(ids, to: collection.id)
                            return true
                        }
                        .contextMenu {
                            Button("Rename…") { renaming = collection }
                            Button("Delete Collection", role: .destructive) {
                                store.deleteCollection(collection.id)
                            }
                        }
                }
                .onMove { store.moveCollections(from: $0, to: $1) }

                if store.collections.isEmpty {
                    Text("No collections yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help("Make one with New Collection below, then drag icons onto it.")
                        .selectionDisabled()
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ColorBarView()
                Button("New Collection", systemImage: "plus") {
                    NotificationCenter.default.post(name: .newCollection, object: nil)
                }
                .buttonStyle(.borderless)
                .help("New collection (⇧⌘N)")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }
}

/// What a dragged icon carries: the ids of the icons being dragged (all the
/// selected ones when the drag starts on a selected icon).
struct IconDrag: Codable, Transferable {
    let iconIDs: [String]

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}

/// The picture under the pointer while dragging icons.
struct IconDragPreview: View {
    let item: IconItem
    let count: Int

    var body: some View {
        LocalFileImage(url: item.gridImageURL(pixels: 128, isDark: false), revision: item.imageRevision)
            .scaledToFit()
            .frame(width: 64, height: 64)
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text("\(count)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor))
                        .offset(x: 6, y: -6)
                }
            }
    }
}
