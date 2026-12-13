import SwiftUI

/// About iconzzz: the icon, the version, who made it and where to find her.
/// Shown in its own window from the app menu and as the About tab in Settings.
struct AboutView: View {
    @EnvironmentObject private var store: IconLibraryStore

    private static let links: [(title: String, url: String, image: LinkGlyph)] = [
        ("akakika.com", "https://akakika.com", .symbol("globe")),
        ("X", "https://x.com/akakikaaa", .svg(BrandMarks.x)),
        ("GitHub", "https://github.com/aka-kika", .svg(BrandMarks.github)),
    ]

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)

            Text("iconzzz")
                .font(.system(size: 20, weight: .semibold))
                .padding(.top, 8)
            Text(versionText)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.top, 2)

            Text("Crop, name and keep every app icon you make.")
                .font(.system(size: 12.5))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 380)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)

            // about.credit, then her three marks: 18 pt in 40 pt squares,
            // radius 10, 12 apart.
            VStack(spacing: 10) {
                Text("MADE BY KIKA")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    ForEach(Self.links, id: \.title) { link in
                        SocialSquare(title: link.title, url: link.url, glyph: link.image)
                    }
                }
            }
            .padding(.top, 20) // space.panel

            Divider()
                .frame(maxWidth: 380)
                .padding(.vertical, 14) // inspector.divider over and under

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 3) {
                statusRow("Library", "\(store.items.count.formatted()) icons")
                statusRow("Apple Intelligence", RenameSuggestionService.availability.explanation ?? "Ready")
                statusRow("Icon Composer", IconComposerService.isAvailable ? "Found" : "Not installed")
            }
            .font(.system(size: 11))

            Text("© 2026 AKAKIKA.COM")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 14)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }

    private func statusRow(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            Text(value)
                .lineLimit(1)
        }
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info["CFBundleVersion"] as? String
        return build.map { "Version \(version) (\($0))" } ?? "Version \(version)"
    }
}

/// One of her links: the mark in a soft square that brightens under the
/// pointer (hover.square: 0.085 at rest, 0.13 on; the mark muted, then ink).
private struct SocialSquare: View {
    let title: String
    let url: String
    let glyph: LinkGlyph
    @State private var isHovering = false

    var body: some View {
        Link(destination: URL(string: url)!) {
            glyph.view
                .frame(width: 18, height: 18)
                .foregroundStyle(isHovering ? Color.primary : Color.secondary)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(isHovering ? 0.13 : 0.085))
                )
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .onHover { inside in
            withAnimation(.easeOut(duration: inside ? 0.12 : 0.22)) { isHovering = inside }
        }
    }
}

/// A link's picture: an SF Symbol, or a brand mark SF Symbols does not have.
private enum LinkGlyph {
    case symbol(String)
    case svg(String)

    @ViewBuilder
    var view: some View {
        switch self {
        case .symbol(let name):
            Image(systemName: name)
                .resizable()
                .scaledToFit()
                .fontWeight(.medium)
        case .svg(let source):
            if let image = BrandMarks.image(source) {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
            }
        }
    }
}

/// The X and GitHub marks as SVG, drawn as template images so they take the
/// text colour like an SF Symbol.
private enum BrandMarks {
    static let x = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M18.244 2.25h3.308l-7.227 8.26 8.502 11.24H16.17l-5.214-6.817L4.99 21.75H1.68l7.73-8.835L1.254 2.25H8.08l4.713 6.231zm-1.161 17.52h1.833L7.084 4.126H5.117z"/></svg>
    """

    static let github = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><path d="M8 0c4.42 0 8 3.58 8 8a8.013 8.013 0 0 1-5.45 7.59c-.4.08-.55-.17-.55-.38 0-.27.01-1.13.01-2.2 0-.75-.25-1.23-.54-1.48 1.78-.2 3.65-.88 3.65-3.95 0-.88-.31-1.59-.82-2.15.08-.2.36-1.02-.08-2.12 0 0-.67-.22-2.2.82-.64-.18-1.32-.27-2-.27-.68 0-1.36.09-2 .27-1.53-1.03-2.2-.82-2.2-.82-.44 1.1-.16 1.92-.08 2.12-.51.56-.82 1.28-.82 2.15 0 3.06 1.86 3.75 3.64 3.95-.23.2-.44.55-.51 1.07-.46.21-1.61.55-2.33-.66-.15-.24-.6-.83-1.23-.82-.67.01-.27.38.01.53.34.19.73.9.82 1.13.16.45.68 1.31 2.69.94 0 .67.01 1.3.01 1.49 0 .21-.15.45-.55.37A7.995 7.995 0 0 1 0 8c0-4.42 3.58-8 8-8Z"/></svg>
    """

    static func image(_ source: String) -> NSImage? {
        guard let image = NSImage(data: Data(source.utf8)) else { return nil }
        image.isTemplate = true
        return image
    }
}
