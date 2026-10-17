import SwiftUI

/// Where each part of the library sits on disk.
struct LibrarySettingsView: View {
    @EnvironmentObject private var store: IconLibraryStore

    var body: some View {
        Form {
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
                Text("Names, crops and descriptions are kept in one file. It is copied to Backups before every change — at most once a minute, plus a labelled copy before every rename, trash or bulk run.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }
}
