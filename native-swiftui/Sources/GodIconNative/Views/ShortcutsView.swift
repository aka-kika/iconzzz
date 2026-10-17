import SwiftUI

/// Help › Keyboard Shortcuts (⌘?) over a dimmed window. A click anywhere
/// outside the card, Esc, ⌘? again or Done closes it.
struct ShortcutsOverlay: View {
    @EnvironmentObject private var store: IconLibraryStore

    var body: some View {
        ZStack {
            // A button, not a tap gesture, so VoiceOver can close it too.
            Button {
                store.isShowingShortcuts = false
            } label: {
                Color.black.opacity(0.28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .ignoresSafeArea()
            .accessibilityLabel("Close keyboard shortcuts")

            ShortcutsView { store.isShowingShortcuts = false }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(nsColor: .windowBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(.primary.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
                // Clicks on the card stay on the card.
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .onTapGesture { }
                .padding(24)
        }
    }
}

/// Every key the app answers to, on one page. Keep in step with the menus in
/// GodIconNativeApp and with KeyboardRouter.
struct ShortcutsView: View {
    var close: () -> Void

    private static let groups: [(title: String, rows: [(keys: String, action: String)])] = [
        ("Library", [
            ("⌘1  ⌘2  ⌘3", "Active · All · Used"),
            ("← → ↑ ↓", "Move between icons"),
            ("⌘A", "Select all icons"),
            ("⌘+  ⌘–  ⌘0", "Larger · smaller · actual size"),
            ("⌘R", "Reload the library"),
        ]),
        ("Find", [
            ("⌘F", "Search by name or what it shows"),
            ("esc", "Clear the colour, then the search"),
        ]),
        ("Collections", [
            ("⇧⌘N", "New collection"),
            ("drag", "Icons onto a collection to add them"),
            ("⌘⌫", "In a collection: remove from it"),
            ("⌥⌘⌫", "In a collection: move to Trash"),
        ]),
        ("Window", [
            ("⌃⌘S", "Show or hide the sidebar"),
            ("⌥⌘I", "Show or hide the inspector"),
        ]),
        ("Look", [
            ("space", "Default → Dark → Mono"),
            ("⌥⌘L", "The same, from the View menu"),
        ]),
        ("Icon", [
            ("⌘S", "Save crop"),
            ("⌥⌘R", "Reset crop"),
            ("return", "Edit the name"),
            ("⌃⌘N", "Suggest a name"),
            ("⌃⌘R", "Rename with Apple Intelligence"),
            ("⌘O", "Open in Icon Composer"),
            ("⌘⌫", "Move to Trash"),
        ]),
        ("Copy, import, export", [
            ("⌘C", "Copy the icon — picture and file"),
            ("⌥⌘C", "Copy the output folder's path"),
            ("⌘V", "Paste images to import them"),
            ("⇧⌘I", "Import images"),
            ("⇧⌘E", "Export the icon set"),
            ("⇧⌘R", "Show in Finder"),
            ("⌘Z", "Undo"),
        ]),
        ("App", [
            ("⌘,", "Settings"),
            ("⌘?", "This list"),
        ]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Keyboard Shortcuts")
                .font(.title3.weight(.semibold))

            HStack(alignment: .top, spacing: 36) {
                column(Self.groups.prefix(5))
                column(Self.groups.suffix(3))
            }

            HStack {
                Text("Space, the arrows, return and esc work when you are not typing in a field; in the sidebar the arrows move between rows. Click outside to close.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done", action: close)
            }
        }
        .padding(24)
        .frame(width: 660)
    }

    private func column(_ groups: ArraySlice<(title: String, rows: [(keys: String, action: String)])>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 6) {
                    Text(group.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(group.rows, id: \.keys) { row in
                        HStack(spacing: 12) {
                            Text(row.action)
                            Spacer(minLength: 12)
                            Text(row.keys)
                                .font(.system(.callout, design: .rounded).weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.quaternary.opacity(0.6)))
                        }
                        .font(.callout)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
