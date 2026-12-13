import SwiftUI

/// Appearance (System, Light, Dark): a row of Settings › General.
/// Stored under `LookSwitcher.appearanceKey` ("appearance"), as before.
struct AppearanceRow: View {
    @AppStorage(LookSwitcher.appearanceKey) private var appearance = "system"

    var body: some View {
        Picker("Appearance", selection: $appearance) {
            Text("System").tag("system")
            Text("Light").tag("light")
            Text("Dark").tag("dark")
        }
        .pickerStyle(.segmented)
    }
}

/// Mono › Tinted: the colour Icon Composer's Mono icons are previewed in.
/// In Settings › Icon Composer (Kika, 2026-12-12). Same keys as before
/// (monoTintChoice, monoTintValue; MonoTint keeps monoTintTag), so a choice
/// made in 0.8 carries over.
struct MonoTintSection: View {
    @AppStorage(MonoTint.choiceKey) private var tintChoice = MonoTint.Choice.mac.rawValue
    @AppStorage(MonoTint.customValueKey) private var tintValue = 0.62

    var body: some View {
        Section {
            Picker("Tint", selection: $tintChoice) {
                ForEach(MonoTint.Choice.allCases) { choice in
                    Text(tintTitle(choice)).tag(choice.rawValue)
                }
            }
            // A value, not an action: the ink (color-60-30-10).
            .tint(IconTheme.text)
            if tintChoice == MonoTint.Choice.custom.rawValue {
                LabeledContent("Colour") {
                    TintSlider(value: $tintValue)
                        .frame(maxWidth: 260)
                }
            }
        } header: {
            Text("Mono › Tinted")
        } footer: {
            Text("The colour of the Tinted look in the preview, the grid and exports. \"Same as the Mac\" follows System Settings › Appearance › Icon & widget style, so it matches your Dock.")
        }
        .onChange(of: tintChoice) { MonoTint.refresh() }
        .onChange(of: tintValue) { MonoTint.refresh() }
    }

    private func tintTitle(_ choice: MonoTint.Choice) -> String {
        guard choice == .mac else { return choice.title }
        let name = MonoTint.macTintName.map { $0 == "Other" ? "custom colour" : $0 } ?? "not set"
        return "\(choice.title) (\(name))"
    }
}

/// A strip of the tints ictool can make, left to right around its colour wheel.
private struct TintSlider: View {
    @Binding var value: Double

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(
                        stops: stride(from: 0.0, through: 0.98, by: 0.07).map {
                            .init(color: Color(nsColor: MonoTint.displayColor(for: $0)), location: $0 / 0.98)
                        },
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
                    .frame(height: 8)
                Circle()
                    .fill(Color(nsColor: MonoTint.displayColor(for: value)))
                    .frame(width: 16, height: 16)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .shadow(color: .black.opacity(0.3), radius: 1)
                    .offset(x: value / 0.98 * width - 8)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                value = min(0.98, max(0, drag.location.x / width * 0.98))
            })
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel("Tint colour")
        .accessibilityAdjustableAction { direction in
            value = min(0.98, max(0, value + (direction == .increment ? 0.02 : -0.02)))
        }
    }
}
