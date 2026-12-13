import SwiftUI

/// The inspector while more than one icon is selected: a few of them, how
/// many, and only the actions that work on all of them at once.
struct ManySelectedInspector: View {
    @EnvironmentObject private var store: IconLibraryStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let items = store.selectedItems
        VStack(alignment: .leading, spacing: 14) {
            preview(Array(items.prefix(4)))

            // The count is the inspector's title, on the traffic lights' row.
            Text("⇧-click, ⌘-click or drag a box to change the selection")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            // 14 over and under (inspector.divider): the stack's own spacing.
            Divider()

            VStack(spacing: 2) {
                Menu {
                    ForEach(store.collections) { collection in
                        Button(collection.name) {
                            store.addIcons(store.orderedSelectedIDs, to: collection.id)
                        }
                        .disabled(store.selection == .collection(collection.id))
                    }
                    if store.collections.isEmpty {
                        Button("No Collections Yet") { }.disabled(true)
                    }
                } label: {
                    InspectorRowLabel(title: "Add to Collection", systemImage: "folder", trailingSymbol: "chevron.up.chevron.down")
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .accessibilityLabel("Add to Collection")

                InspectorActionRow(title: "New Collection from Selection", systemImage: "plus.rectangle.on.folder") {
                    NotificationCenter.default.post(name: .newCollection, object: store.orderedSelectedIDs)
                }

                InspectorActionRow(title: "Add Tag…", systemImage: "tag") {
                    NotificationCenter.default.post(name: .addTag, object: store.orderedSelectedIDs)
                }

                if let collection = store.currentCollection {
                    InspectorActionRow(title: "Remove from \u{201C}\(collection.name)\u{201D}", systemImage: "minus.circle") {
                        store.removeSelectionFromCurrentCollection()
                    }
                }

                if RenameSuggestionService.availability.isPossible {
                InspectorActionRow(title: "Rename with Apple Intelligence", systemImage: AppSymbol.appleIntelligence) {
                    Task { await store.renameSelectedWithAI() }
                }
                .disabled(!RenameSuggestionService.availability.isReady || store.isSuggestingName || store.isNamingLibrary)
                .help(RenameSuggestionService.availability.explanation ?? "Name each icon from what it shows, on-device. ⌘Z puts the names back.")
                }

                InspectorActionRow(
                    title: store.allUsed(items) ? "Mark Active" : "Mark Used",
                    systemImage: store.allUsed(items) ? "circle" : "checkmark.circle"
                ) {
                    Task { await store.setUsed(items, to: !store.allUsed(items)) }
                }

                InspectorActionRow(title: "Copy", systemImage: "doc.on.doc") {
                    store.copySelectedIcons()
                }

                InspectorActionRow(title: "Show in Finder", systemImage: "folder") {
                    store.reveal(items)
                }

                Divider()
                    .padding(.vertical, 12)

                // The count is in the heading above and in the question.
                InspectorActionRow(title: "Move to Trash", systemImage: "trash", role: .destructive) {
                    store.requestTrash(items)
                }
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Up to four of the selected icons, two by two, in the space the single
    /// icon's preview takes.
    private func preview(_ items: [IconItem]) -> some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(items) { item in
                LocalFileImage(
                    url: item.gridImageURL(pixels: 120 * displayScale, isDark: colorScheme == .dark),
                    revision: item.imageRevision
                )
                .scaledToFit()
                .frame(maxWidth: 110, maxHeight: 110)
                .clipShape(TileShape())
                .shadow(color: .black.opacity(0.08), radius: 4, y: 3)
            }
        }
        // No plate, as the one-icon preview (Kika, 13 Dec).
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// An icon's own corner: Apple's macOS 26 icon roundness at whatever size it is
/// drawn at, as in the grid.
struct TileShape: Shape {
    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: min(rect.width, rect.height) * CropSettings.appleRoundness, style: .continuous)
            .path(in: rect)
    }
}
