import SwiftUI

/// The library: where it lives (and switching it), how icons come in, and
/// where each part sits on disk. Library Folder and Import moved here from
/// General in 0.9.0 (Kika, 2026-12-12: General is only Open at login,
/// Appearance and Show scroll bars).
struct LibrarySettingsView: View {
    @EnvironmentObject private var store: IconLibraryStore

    var body: some View {
        Form {
            Section {
                LabeledContent("Library Folder") {
                    HStack(spacing: 8) {
                        Text(displayPath(store.rootURL))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(store.rootURL.path)
                        Button("Change…") {
                            LibraryLocation.chooseNewLocation(current: store.rootURL)
                        }
                        // A secondary button: the ink, not the accent (color-60-30-10).
                        .tint(IconTheme.text)
                        Button {
                            store.reveal(store.rootURL)
                        } label: {
                            Label("Show in Finder", systemImage: "folder")
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Show in Finder")
                    }
                }
            } header: {
                Text("Library")
            } footer: {
                Text("Everything iconzzz keeps lives in this folder. Missing folders are created when the app opens. Change it to open another library, or to start a new one in an empty folder.")
            }

            Section {
                // Shown off while Apple Intelligence can't run, so a greyed toggle
                // never looks switched on; her stored choice is kept for later.
                Toggle("Name new icons with Apple Intelligence", isOn: RenameSuggestionService.availability.isReady
                       ? $store.namesNewIconsWithAI : .constant(false))
                    .disabled(!RenameSuggestionService.availability.isReady)
            } header: {
                Text("Import")
            } footer: {
                Text(RenameSuggestionService.availability.explanation
                     ?? "Imported icons are named from what they show. The image never leaves this Mac. Adds about a second per icon; off means names come from the file name.")
            }
            Section {
                SettingsPathRow(title: "Icons", url: store.collectionURL)
                SettingsPathRow(title: "Icon Sets", url: store.outputURL)
                SettingsPathRow(title: "Originals", url: store.originalsURL)
                SettingsPathRow(title: "Imported Files", url: store.doneURL)
                SettingsPathRow(title: "Exports", url: store.exportURL)
            } header: {
                Text("Folders")
            } footer: {
                Text("Icons are the gallery images; Icon Sets hold every size; Originals are what each crop starts from; Imported Files are the images as you imported them.")
            }

            Section {
                LabeledContent("Icons", value: store.items.count.formatted())
                SettingsPathRow(title: "Names & Crops", url: store.metadataURL)
                SettingsPathRow(title: "Backups", url: store.backups.directory.deletingLastPathComponent())
            } header: {
                Text("Data")
            } footer: {
                Text("Names, crops, tags and collections are kept in one file. It is copied to Backups when it changes, at most once a minute, plus a labelled copy before every trash, rename and library-wide run.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 20)
        .padding(.bottom, 20) // space.panel, as the sides
    }

    private func displayPath(_ url: URL) -> String {
        url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }
}
