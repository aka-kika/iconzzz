import SwiftUI

/// The colour slider at the bottom of the sidebar: greys for icons with no
/// colour, then the hue circle. Dragging it is always a loose search — the colour and its neighbours,
/// closest first. An exact search only comes from clicking one of an icon's
/// colours in the inspector; it shows here as a chip, and touching the slider
/// goes back to loose. Esc or the × clears it.
struct ColorBarView: View {
    @EnvironmentObject private var store: IconLibraryStore
    @AppStorage("colorBarPosition") private var position = ColorIndex.neutralShare + (1 - ColorIndex.neutralShare) * 255 / 360

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Colour")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                if case .precise(let swatch) = store.colorQuery {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(hex: swatch.hex))
                            .frame(width: 8, height: 8)
                        Text("Exact")
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(.quaternary))
                    .help("Icons whose main colour is exactly this one. Drag the slider for nearby colours too.")
                }
                Spacer()
                if store.colorQuery != nil {
                    Button {
                        store.colorQuery = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear the colour (Esc)")
                    .accessibilityLabel("Clear the colour")
                }
            }
            .frame(height: 16)

            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Self.track)
                        .frame(height: 8)

                    Circle()
                        .fill(Color(nsColor: ColorIndex.color(at: knobPosition)))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                        .shadow(color: .black.opacity(0.35), radius: 1)
                        .opacity(store.colorQuery == nil ? 0.5 : 1)
                        .offset(x: knobPosition * width - 8)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            position = min(0.999, max(0, value.location.x / max(width, 1)))
                            store.colorQuery = .free(position: position)
                        }
                )
            }
            .frame(height: 18)
            .accessibilityElement()
            .accessibilityLabel("Colour")
            .accessibilityValue(store.colorQuery == nil ? "Off" : "On")
            .accessibilityAdjustableAction { direction in
                position = min(0.999, max(0, position + (direction == .increment ? 0.02 : -0.02)))
                store.colorQuery = .free(position: position)
            }
        }
        .help("Drag to show icons with this colour, closest first")
    }

    private var knobPosition: Double {
        if case .precise(let swatch) = store.colorQuery {
            return ColorIndex.position(for: swatch)
        }
        return position
    }

    /// Grey ramp, a hairline gap, then the hue circle at even perceptual steps.
    private static let track: LinearGradient = {
        let n = ColorIndex.neutralShare
        var stops: [Gradient.Stop] = [
            .init(color: Color(nsColor: ColorIndex.oklch(0.1, 0, 0)), location: 0),
            .init(color: Color(nsColor: ColorIndex.oklch(0.95, 0, 0)), location: n - 0.012),
            .init(color: .clear, location: n - 0.011),
            .init(color: .clear, location: n - 0.001)
        ]
        for h in stride(from: 0.0, through: 360, by: 15) {
            stops.append(.init(color: Color(nsColor: ColorIndex.oklch(0.72, 0.13, h)), location: n + (1 - n) * h / 360))
        }
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }()
}
