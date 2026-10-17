import SwiftUI

struct GeneralSettingsView: View {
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
                Toggle("Name new icons with Apple Intelligence", isOn: $store.namesNewIconsWithAI)
                    .disabled(!RenameSuggestionService.availability.isReady)
            } header: {
                Text("Import")
            } footer: {
                Text(RenameSuggestionService.availability.explanation
                     ?? "Imported icons are named from what they show. The image never leaves this Mac. Adds about a second per icon; off means names come from the file name.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    private func displayPath(_ url: URL) -> String {
        url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }
}
