import SwiftUI

struct CropStageView: View {
    let item: IconItem
    @Binding var crop: CropSettings
    /// What the crop is applied to: the icon's original (or, for an icon not
    /// yet saved since non-destructive crop, its gallery image).
    var cropSourceURL: URL?
    /// A tinted or clear preview from Icon Composer, shown instead of the icon's
    /// own image while that style is picked.
    var styleImageURL: URL?
    @GestureState private var dragTranslation: CGSize = .zero
    @State private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(IconGridGuide.defaultsKey) private var showsIconGrid = false

    var body: some View {
        GeometryReader { proxy in
            let length = min(proxy.size.width, proxy.size.height)

            Group {
                if item.hasComposerDocument {
                    composerPreview(length: length)
                } else {
                    cropPreview(length: length)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.hasComposerDocument ? "Icon preview" : "Icon crop preview")
        .accessibilityValue(item.hasComposerDocument ? "Edited in Icon Composer" : "Drag to reposition the icon")
    }

    /// An Icon Composer render is the finished icon: it brings its own shape,
    /// glass rim and transparent corners. Shown as it is, on the panel — no
    /// checkerboard to show through the corners, no clip to shave them, and no
    /// drag, since Save renders from the document and ignores any crop.
    private func composerPreview(length: CGFloat) -> some View {
        LocalFileImage(
            url: styleImageURL ?? item.imageURL(forDarkAppearance: colorScheme == .dark),
            revision: styleImageURL?.lastPathComponent ?? previewRevision
        )
        .scaledToFit()
        .frame(width: length, height: length)
    }

    /// A PNG being cropped: checkerboard behind it to show what is transparent,
    /// clipped to the icon shape, draggable.
    private func cropPreview(length: CGFloat) -> some View {
        let previewScale = length / 1024
        let guideVisible = isHovering || dragTranslation != .zero
        let displayOffset = CGSize(
            width: crop.offsetX * previewScale + dragTranslation.width,
            height: crop.offsetY * previewScale + dragTranslation.height
        )
        let shape = RoundedRectangle(cornerRadius: length * crop.roundness, style: .continuous)

        return ZStack {
            CheckerboardView()

            LocalFileImage(
                url: cropSourceURL ?? item.imageURL,
                revision: cropSourceRevision
            )
                .scaledToFill()
                .frame(width: length, height: length)
                .scaleEffect(crop.zoom)
                .offset(displayOffset)

            if showsIconGrid {
                IconGridGuide()
            } else {
                CenterGuideView()
                    .opacity(guideVisible ? 1 : 0)
            }
        }
        .frame(width: length, height: length)
        .clipShape(shape)
        .overlay {
            shape.stroke(.quaternary, lineWidth: 1)
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .gesture(
            DragGesture()
                .updating($dragTranslation) { value, state, _ in
                    state = value.translation
                }
                .onEnded { value in
                    crop.offsetX += value.translation.width / previewScale
                    crop.offsetY += value.translation.height / previewScale
                }
        )
    }

    /// Reloads the preview when the source file changes on disk.
    private var cropSourceRevision: String {
        let url = cropSourceURL ?? item.imageURL
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let modified = values?.contentModificationDate?.timeIntervalSinceReferenceDate ?? 0
        return "\(url.lastPathComponent)-\(modified)-\(values?.fileSize ?? 0)"
    }

    private var previewRevision: String {
        colorScheme == .dark && item.darkImageURL != nil ? "\(item.imageRevision)-dark" : item.imageRevision
    }

}
