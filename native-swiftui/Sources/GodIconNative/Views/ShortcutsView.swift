import SwiftUI

/// Help › Keyboard Shortcuts (⌘? or ⌘/), floating over the window. A click anywhere
/// outside the card, Esc, ⌘? again or Done closes it.
struct ShortcutsOverlay: View {
    @EnvironmentObject private var store: IconLibraryStore

    var body: some View {
        ZStack {
            // A button, not a tap gesture, so VoiceOver can close it too.
            Button {
                store.isShowingShortcuts = false
            } label: {
                Color.clear
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .ignoresSafeArea()
            .accessibilityLabel("Close keyboard shortcuts")

            ShortcutsView { store.isShowingShortcuts = false }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(IconTheme.paper)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(.primary.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
                // Clicks on the card stay on the card.
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
            ("⌘+  ⌘–  ⌘0", "Icon size"),
            ("⌘R", "Reload the library"),
        ]),
        ("Select many", [
            ("⇧ click", "Select a range"),
            ("⌘ click", "Add or take away one"),
            ("drag", "A box over empty space"),
            ("⇧ ← → ↑ ↓", "Grow the selection"),
            ("⌘A", "Select all icons"),
            ("⌫", "Move them to Trash (asks first)"),
        ]),
        ("Find", [
            ("⌘F", "Name, tag or what it shows"),
            ("esc", "Clear the colour, then the search"),
        ]),
        ("Collections", [
            ("⇧⌘N", "New collection"),
            ("⌥⌘N", "New one from the selection"),
            ("drag", "Drop icons on one to add them"),
            ("⌫  ⌘⌫", "In a collection: remove from it"),
            ("⌥⌘⌫", "In a collection: move to Trash"),
        ]),
        ("Window", [
            ("⌃⌘S", "Show or hide the sidebar"),
            ("⌥⌘I", "Show or hide the inspector"),
        ]),
        ("Look", [
            ("⌥⌘L", "Default → Dark → Mono"),
            ("⌥⌘G", "Show or hide the icon grid"),
        ]),
        ("Icon", [
            ("space", "Open it large to crop; space again closes"),
            ("⌘S", "Save crop"),
            ("⌥⌘R", "Reset crop"),
            ("return", "Edit the name"),
            ("⌃⌘N", "Suggest a name"),
            ("⌃⌘R", "Rename with Apple Intelligence"),
            ("⌥⌘T", "Add a tag to the selected icons"),
            ("Icon menu", "Tag the whole library"),
            ("⌘O", "Open in Icon Composer"),
            ("⌘⌫", "Move to Trash"),
        ]),
        ("Copy, import, export", [
            ("⌘C", "Copy the icons, picture and file"),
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

    // Sizes from the manual's shortcuts card: padding 22, title 12.5,
    // two 250 pt columns 28 apart, groups 16 apart, labels 10.5 semibold
    // capitals, rows 12 pt 3 apart, key caps 17 high with radius 4.
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Keyboard Shortcuts")
                .font(.system(size: 12.5, weight: .semibold))

            HStack(alignment: .top, spacing: 28) {
                column(Self.groups.prefix(4))
                column(Self.groups.suffix(5))
            }

            HStack(alignment: .bottom) {
                Text("Space, the arrows, return, delete and esc work when you are not typing in a field. Click outside to close.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 16)
                Button("Done", action: close)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20) // space.panel
        .frame(width: 250 * 2 + 28 + 20 * 2)
    }

    private func column(_ groups: ArraySlice<(title: String, rows: [(keys: String, action: String)])>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.title.uppercased())
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 3)
                    ForEach(group.rows, id: \.keys) { row in
                        HStack(spacing: 12) {
                            Text(row.action)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text(row.keys)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .frame(height: 17)
                                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.quaternary.opacity(0.6)))
                        }
                        .font(.system(size: 12))
                    }
                }
            }
        }
        .frame(width: 250, alignment: .leading)
    }
}
