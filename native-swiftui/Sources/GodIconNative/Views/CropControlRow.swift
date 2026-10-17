import SwiftUI

struct CropControlRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let valueText: String

    var body: some View {
        LabeledContent {
            HStack(spacing: 10) {
                Slider(value: $value, in: range)
                    .tint(Color.secondary)

                Text(valueText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 38, alignment: .trailing)
            }
        } label: {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .controlSize(.small)
    }
}
