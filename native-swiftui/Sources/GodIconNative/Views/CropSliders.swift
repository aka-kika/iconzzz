import SwiftUI

/// Zoom, X, Y and Round for the icon being cropped: in the inspector and in
/// the large editor (Space), on the same draft.
struct CropSliders: View {
    @ObservedObject var draft: CropDraft

    var body: some View {
        let isDefaultRound = abs(draft.settings.roundness - CropSettings.appleRoundness) < 0.0005
        return Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
            CropControlRow(title: "Zoom", value: $draft.settings.zoom, range: 0.45...2.4, valueText: draft.settings.zoom.formatted(.number.precision(.fractionLength(2))))
            CropControlRow(title: "X", value: $draft.settings.offsetX, range: -360...360, valueText: draft.settings.offsetX.formatted(.number.precision(.fractionLength(0))))
            CropControlRow(title: "Y", value: $draft.settings.offsetY, range: -360...360, valueText: draft.settings.offsetY.formatted(.number.precision(.fractionLength(0))))
            CropControlRow(
                title: "Round",
                value: $draft.settings.roundness,
                range: CropSettings.roundnessRange,
                valueText: draft.settings.roundness.formatted(.number.precision(.fractionLength(2...3))),
                marked: !isDefaultRound,
                markHelp: "This icon only. The default stays at Apple's macOS 26 shape.",
                stops: CropSettings.appleShapes
            )
            .help(isDefaultRound
                  ? "Apple's icon shape on macOS 26 and later."
                  : "This icon only. The default stays at Apple's macOS 26 shape.")
        }
        .padding(.top, 2)
    }
}
