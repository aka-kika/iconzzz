import SwiftUI

struct IconTileView: View {
    let item: IconItem
    let isSelected: Bool
    let size: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @AppStorage(LookSwitcher.monoKey) private var isMono = false
    @AppStorage(LookSwitcher.monoStyleKey) private var monoStyleRaw = MonoStyle.tinted.rawValue
    @AppStorage(MonoTint.tagKey) private var tintTag = ""
    @State private var monoURL: URL?

    var body: some View {
        let cornerRadius = max(14, size * CropSettings.appleHIGRoundness)
        // An Icon Composer render already carries its own shape in the alpha,
        // so clipping it again would shave the corners.
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = colorScheme == .dark
        // Mono exists only for icons with an Icon Composer document; every other
        // icon keeps showing its own image.
        let showMono = isMono && item.hasComposerDocument ? monoURL : nil

        LocalFileImage(
            url: showMono ?? item.gridImageURL(pixels: size * displayScale, isDark: isDark),
            revision: showMono?.lastPathComponent ?? revision(isDark: isDark)
        )
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(item.hasComposerDocument ? AnyShape(Rectangle()) : AnyShape(shape))
            .opacity(item.isUsed ? 0.45 : 1)
            .overlay {
                shape
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: max(2, size * 0.028))
            }
            .shadow(color: .black.opacity(isSelected ? 0.18 : 0.08), radius: isSelected ? size * 0.12 : size * 0.05, y: size * 0.04)
            .task(id: "\(item.id)|\(item.imageRevision)|\(isMono)|\(monoStyleRaw)|\(isDark)|\(tintTag)") {
                await loadMono(isDark: isDark)
            }
            // One element per tile, read by name, so VoiceOver never meets an
            // unlabeled button in the grid.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.displayName)
            .accessibilityValue(accessibilityValue)
    }

    /// What the picture alone does not say: used, or edited in Icon Composer.
    private var accessibilityValue: String {
        [item.isUsed ? "Used" : nil, item.hasComposerDocument ? "Icon Composer" : nil]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    private func revision(isDark: Bool) -> String {
        isDark && item.darkImageURL != nil ? "\(item.imageRevision)-dark" : item.imageRevision
    }

    private func loadMono(isDark: Bool) async {
        guard isMono, let document = item.composerDocumentURL else {
            monoURL = nil
            return
        }
        let rendition = (MonoStyle(rawValue: monoStyleRaw) ?? .tinted).rendition(isDark: isDark)
        let url = try? await Task.detached(priority: .utility) {
            try IconComposerService().preview(of: document, rendition: rendition)
        }.value
        // The detached render does not stop when this task is cancelled. If the
        // look changed meanwhile, a newer task owns the tile: don't let this
        // older result land on top of it.
        guard !Task.isCancelled else { return }
        monoURL = url
    }
}
