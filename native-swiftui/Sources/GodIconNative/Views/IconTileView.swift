import SwiftUI

struct IconTileView: View {
    let item: IconItem
    let isSelected: Bool
    let size: CGFloat
    /// Still waiting for its Apple Intelligence name, just after an import.
    var isNaming = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @AppStorage(LookSwitcher.monoKey) private var isMono = false
    @AppStorage(LookSwitcher.monoStyleKey) private var monoStyleRaw = MonoStyle.tinted.rawValue
    @AppStorage(MonoTint.tagKey) private var tintTag = ""
    @State private var monoURL: URL?
    /// The dark-mode hairline; false turns it off (coordinator review, 2026-12-12).
    static let darkHairline = true

    var body: some View {
        let cornerRadius = max(14, size * CropSettings.appleRoundness)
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
            .shadow(color: .black.opacity(0.08), radius: size * 0.05, y: size * 0.04)
            // In dark mode a near-black icon lost its edge on the grey ground
            // (the shadow does nothing there): the manual's line mix as a
            // 1 pt hairline, dark only.
            .overlay {
                if isDark && Self.darkHairline && !item.hasComposerDocument {
                    shape.strokeBorder(IconTheme.line, lineWidth: 1)
                }
            }
            // Selected: an accent ring with a little air between it and the
            // icon, so it reads on dark and light icons alike.
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: cornerRadius + 3, style: .continuous)
                        .stroke(IconTheme.accent, lineWidth: 2)
                        .padding(-3)
                }
            }
            // A quiet sign while the name is still coming: the Apple
            // Intelligence symbol, small, in a corner. No motion.
            .overlay(alignment: .bottomTrailing) {
                if isNaming {
                    Image(systemName: AppSymbol.appleIntelligence)
                        .font(.system(size: max(9, size * 0.1), weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(4)
                        .background(.regularMaterial, in: Circle())
                        .offset(x: 4, y: 4)
                        .help("Naming with Apple Intelligence")
                }
            }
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
        [isNaming ? "Naming" : nil, item.isUsed ? "Used" : nil, item.hasComposerDocument ? "Icon Composer" : nil]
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
