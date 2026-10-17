import AppKit
import SwiftUI

/// A native segmented control that fills the width it is given, with equal
/// segments. SwiftUI's segmented Picker keeps AppKit's intrinsic width on macOS
/// and only centres itself in a wider frame — measured at 204 pt in a 304 pt
/// column — so it cannot line up with the full-width fields around it.
struct FillingSegmentedControl<Value: Hashable>: NSViewRepresentable {
    let options: [(title: String, value: Value)]
    @Binding var selection: Value
    var controlSize: NSControl.ControlSize = .regular

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: options.map(\.title),
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.segmentChanged(_:))
        )
        control.segmentDistribution = .fillEqually
        control.controlSize = controlSize
        control.font = .systemFont(ofSize: NSFont.systemFontSize(for: controlSize))
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.parent = self
        // SwiftUI pushes its own control size onto hosted views after creation,
        // so the size is re-applied here, not only in makeNSView.
        if control.controlSize != controlSize {
            control.controlSize = controlSize
            control.font = .systemFont(ofSize: NSFont.systemFontSize(for: controlSize))
            control.invalidateIntrinsicContentSize()
        }
        if let index = options.firstIndex(where: { $0.value == selection }),
           control.selectedSegment != index {
            control.selectedSegment = index
        }
    }

    /// Take every point offered across; keep AppKit's own height.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        let intrinsic = nsView.intrinsicContentSize
        return CGSize(width: proposal.width ?? intrinsic.width, height: intrinsic.height)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject {
        var parent: FillingSegmentedControl

        init(parent: FillingSegmentedControl) {
            self.parent = parent
        }

        @objc func segmentChanged(_ sender: NSSegmentedControl) {
            guard parent.options.indices.contains(sender.selectedSegment) else { return }
            parent.selection = parent.options[sender.selectedSegment].value
        }
    }
}
