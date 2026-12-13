import SwiftUI

/// One crop slider as a row of the inspector's slider grid: the label in a
/// column of its own, the track, and the value in a fixed column. Every row
/// shares the columns, so all four tracks start and end on the same lines
/// however long their labels are.
struct CropControlRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let valueText: String
    /// A small accent dot after the label: this icon is off the default.
    var marked = false
    var markHelp: String? = nil
    /// Named values (Apple's two icon shapes on Round): small ticks under the
    /// track that snap the slider there, and the same in the right-click menu.
    var stops: [(label: String, value: Double)] = []
    /// Accent fills or the ink. Kika picked the ink (2026-12-12): the window
    /// keeps three accent marks (selection ring, the picked look, Save).
    static let slidersWearAccent = false // Kika, 2026-12-12: ink

    var body: some View {
        GridRow {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                if marked {
                    Circle()
                        .fill(IconTheme.accent)
                        .frame(width: 5, height: 5)
                        .help(markHelp ?? "")
                        .accessibilityHidden(true)
                }
            }
            .gridColumnAlignment(.leading)

            Slider(value: $value, in: range)
                .tint(Self.slidersWearAccent ? IconTheme.accent : IconTheme.ink.opacity(0.54))
                .controlSize(.small)
                .accessibilityLabel(title)
                .accessibilityValue(valueText)
                .overlay(alignment: .bottom) {
                    if !stops.isEmpty { ticks }
                }
                // VoiceOver reaches the stops as the slider's own actions.
                .accessibilityActions {
                    ForEach(stops, id: \.label) { stop in
                        Button("Apple Shape: \(stop.label)") { value = stop.value }
                    }
                }
                .contextMenu {
                    ForEach(stops, id: \.label) { stop in
                        Button("Apple Shape: \(stop.label)") { value = stop.value }
                    }
                }

            Text(valueText)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing) // fits "0.225"
                .gridColumnAlignment(.trailing)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 22)
    }

    /// The knob's centre travels this far in from each end of a small
    /// slider's track, so a tick sits right under the knob at its value.
    private static let knobInset: CGFloat = 7

    private var ticks: some View {
        GeometryReader { proxy in
            let span = proxy.size.width - Self.knobInset * 2
            ForEach(stops, id: \.label) { stop in
                let fraction = (stop.value - range.lowerBound) / (range.upperBound - range.lowerBound)
                Button { value = stop.value } label: {
                    Capsule()
                        .fill(abs(value - stop.value) < 0.0005 ? IconTheme.ink : IconTheme.muted)
                        .frame(width: 1.5, height: 4)
                        .frame(width: 12, height: 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Apple's icon shape, \(stop.label)")
                .accessibilityHidden(true)
                .position(x: Self.knobInset + span * fraction, y: proxy.size.height - 1)
            }
        }
        .frame(height: 8)
        .offset(y: 7)
    }
}
