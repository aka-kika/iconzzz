import SwiftUI

struct SettingsPathRow: View {
    @EnvironmentObject private var store: IconLibraryStore
    let title: String
    let url: URL

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                Text(displayPath)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(url.path)

                Button {
                    store.copyPath(url)
                } label: {
                    Label("Copy Path", systemImage: "doc.on.doc")
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Copy Path")

                Button {
                    store.reveal(url)
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Reveal in Finder")
            }
        } label: {
            Text(title)
        }
    }

    /// Inside the library: the part after the library folder. Elsewhere: the
    /// path with the home folder shortened to ~.
    private var displayPath: String {
        let root = store.rootURL.path + "/"
        if url.path.hasPrefix(root) {
            return String(url.path.dropFirst(root.count))
        }
        return url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }
}
