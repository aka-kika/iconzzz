import SwiftUI

struct SettingsPathRow: View {
    @EnvironmentObject private var store: IconLibraryStore
    let title: String
    let url: URL
    @State private var copied = false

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
                    // A check in the accent for 1.4 s (Design Ops, hover.copy.done).
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.4))
                        copied = false
                    }
                } label: {
                    Label(copied ? "Copied" : "Copy Path", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copied ? AnyShapeStyle(IconTheme.accent) : AnyShapeStyle(.secondary))
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help(copied ? "Copied" : "Copy Path")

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
